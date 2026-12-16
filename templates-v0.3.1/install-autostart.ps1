# install-autostart.ps1 - 私人影库方案 v0.3.1.1 模板
# 作用：给 OpenList 和 Stash 建「登录后自动启动」计划任务（隐藏窗口、失败自动重启）。
#       CloudDrive2 用它自己的开机自启设置，本脚本不代管，只在最后提醒核对。
# 为什么用登录触发而不是系统服务：CloudDrive2 挂载的盘符在用户会话里，
#       Stash 扫库要看得见这个盘符；服务在 Session 0 里跑可能看不见用户会话的盘符。
#       所以三个组件都放在用户登录会话里启动，顺序靠延迟错开。
# 用法示例：
#   powershell -ExecutionPolicy Bypass -File .\install-autostart.ps1 `
#     -OpenListExe "D:\PrivateLibrary\openlist\openlist.exe" `
#     -StashExe "D:\PrivateLibrary\stash\stash-win.exe" `
#     -StashConfig "D:\PrivateLibrary\stash\config.yml"
# 卸载：加 -Remove
# 注意：本文件含中文，保存时须为 UTF-8 带 BOM，否则 Windows PowerShell 5.1 会按 GBK 解码乱码。
param(
    [string]$OpenListExe,
    [string]$StashExe,
    [string]$StashConfig,
    [switch]$Remove
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

if ($Remove) {
    foreach ($name in @('PrivateLibrary-OpenList', 'PrivateLibrary-Stash')) {
        if (Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $name -Confirm:$false
            Write-Host "已删除计划任务 $name"
        }
    }
    return
}

foreach ($pair in @(
    @('OpenListExe', $OpenListExe), @('StashExe', $StashExe), @('StashConfig', $StashConfig)
)) {
    if (-not $pair[1] -or -not (Test-Path -LiteralPath $pair[1])) {
        throw "参数 -$($pair[0]) 缺失或文件不存在：$($pair[1])"
    }
}

function New-HiddenLauncher([string]$Name, [string]$Exe, [string]$Arguments, [string]$WorkDir) {
    # 用 VBS 隐藏启动，避免每次登录弹黑色控制台窗口
    $vbsPath = Join-Path $ScriptDir "$Name.vbs"
    $exeEsc = $Exe -replace '"', '""'
    $argEsc = $Arguments -replace '"', '""'
    $dirEsc = $WorkDir -replace '"', '""'
    $content = @"
Set shell = CreateObject("WScript.Shell")
shell.CurrentDirectory = "$dirEsc"
shell.Run """$exeEsc"" $argEsc", 0, False
"@
    [System.IO.File]::WriteAllText($vbsPath, $content, (New-Object System.Text.UTF8Encoding($false)))
    return $vbsPath
}

function Register-AutoTask([string]$TaskName, [string]$VbsPath, [string]$Delay) {
    $action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "`"$VbsPath`""
    $trigger = New-ScheduledTaskTrigger -AtLogOn
    $trigger.Delay = $Delay
    $settings = New-ScheduledTaskSettingsSet `
        -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) `
        -ExecutionTimeLimit (New-TimeSpan -Hours 0) `
        -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger `
        -Settings $settings -Force | Out-Null
    Write-Host "计划任务已建：$TaskName（登录后延迟 $Delay 启动）"
}

$openListDir = Split-Path -Parent $OpenListExe
$stashDir = Split-Path -Parent $StashExe

# OpenList 先起（换链依赖它），Stash 晚 30 秒（等 CloudDrive2 盘符就绪再扫库相关初始化）
$vbs1 = New-HiddenLauncher 'start-openlist' $OpenListExe 'server' $openListDir
Register-AutoTask 'PrivateLibrary-OpenList' $vbs1 'PT30S'

$vbs2 = New-HiddenLauncher 'start-stash' $StashExe "-c `"$StashConfig`"" $stashDir
Register-AutoTask 'PrivateLibrary-Stash' $vbs2 'PT1M'

Write-Host ''
Write-Host '提醒：CloudDrive2 请在它自己的设置里打开开机自启并确认挂载盘符自动恢复，'
Write-Host '然后按主文档验收清单做一次重启实测，三个组件都要在登录后自动可用。'
