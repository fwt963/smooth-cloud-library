# install-handler.ps1 - 私人影库方案 v0.3.1.1 模板
# 作用：注册 potplayerdirect:// 协议、写 Chrome/Edge 免弹窗策略、
#       初始化 handler 配置与只读账号密码/token 缓存文件并收紧权限。
# 用法：在 handler 目录下运行  powershell -ExecutionPolicy Bypass -File .\install-handler.ps1
#       可选参数 -StashOrigin 指定 Stash 地址（默认 http://127.0.0.1:9999）
# 注意：本文件含中文，保存时须为 UTF-8 带 BOM，否则 Windows PowerShell 5.1 会按 GBK 解码乱码。
param(
    [string]$StashOrigin = 'http://127.0.0.1:9999'
)

$ErrorActionPreference = 'Stop'
$HandlerDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$HandlerScript = Join-Path $HandlerDir 'potplayer-direct-handler.ps1'
if (-not (Test-Path -LiteralPath $HandlerScript)) {
    throw "同目录找不到 potplayer-direct-handler.ps1，请先把模板文件放到安装目录的 handler 子目录"
}

# 1. 注册自定义协议（当前用户，无需管理员）
$protocolKey = 'HKCU:\Software\Classes\potplayerdirect'
$commandKey = "$protocolKey\shell\open\command"
New-Item -Path $commandKey -Force | Out-Null
Set-ItemProperty -Path $protocolKey -Name '(Default)' -Value 'URL:PotPlayer Direct Play'
Set-ItemProperty -Path $protocolKey -Name 'URL Protocol' -Value ''
$command = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" "%1"' -f $HandlerScript
Set-ItemProperty -Path $commandKey -Name '(Default)' -Value $command
Write-Host "协议已注册：potplayerdirect:// -> $HandlerScript"

# 2. Chrome / Edge 免弹窗策略：只放行 Stash 本机页面自动打开 potplayerdirect 协议
#    策略 AutoLaunchProtocolsFromOrigins 是 Policies 键下的 REG_SZ 值，内容为 JSON 数组。
#    这里写当前用户（HKCU，免管理员）；写完必须重启浏览器并到 chrome://policy、edge://policy
#    核对策略已生效，Edge 的 HKCU 写法官方文档未明示，不生效时改走 HKLM（需管理员，见主文档）。
foreach ($browserKey in @(
    'HKCU:\Software\Policies\Google\Chrome',
    'HKCU:\Software\Policies\Microsoft\Edge'
)) {
    New-Item -Path $browserKey -Force | Out-Null
    $entries = @()
    $existing = (Get-ItemProperty -Path $browserKey -Name 'AutoLaunchProtocolsFromOrigins' -ErrorAction SilentlyContinue).AutoLaunchProtocolsFromOrigins
    if ($existing) {
        try { $entries = @($existing | ConvertFrom-Json) } catch {
            throw "已有 AutoLaunchProtocolsFromOrigins 策略不是合法 JSON，先备份并人工核对，不要直接覆盖：$browserKey"
        }
    }
    # 保留客户已有的其他协议条目，只替换/新增 potplayerdirect 这一条
    $entries = @($entries | Where-Object { $_.protocol -ne 'potplayerdirect' })
    $entries += [ordered]@{ protocol = 'potplayerdirect'; allowed_origins = @($StashOrigin) }
    $policyJson = ConvertTo-Json -InputObject @($entries) -Compress -Depth 4
    Set-ItemProperty -Path $browserKey -Name 'AutoLaunchProtocolsFromOrigins' -Value $policyJson -Type String
    Write-Host "免弹窗策略已写入：$browserKey"
}
Write-Host '注意：浏览器策略需重启浏览器后生效，并到 chrome://policy / edge://policy 核对。'

# 3. 初始化配置文件（已存在则不覆盖）
$configPath = Join-Path $HandlerDir 'handler-config.json'
if (-not (Test-Path -LiteralPath $configPath)) {
    Copy-Item -LiteralPath (Join-Path $HandlerDir 'handler-config.example.json') -Destination $configPath
    Write-Host '已生成 handler-config.json，请按主文档填真实值（盘符、PotPlayer 路径等）。'
} else {
    Write-Host 'handler-config.json 已存在，不覆盖。'
}

# 4. 只读账号密码文件与 token 缓存文件：不存在则建空文件并收紧 ACL（只许当前用户读写）
#    密码文件由客户填只读账号密码；token 文件是 handler 自动登录后的 JWT 缓存，不要手工填
#    OpenList 设置页的永久令牌（那是 admin 等价权限，绝不能用）。
$passwordPath = Join-Path $HandlerDir 'openlist-readonly-password.txt'
if (-not (Test-Path -LiteralPath $passwordPath)) {
    New-Item -ItemType File -Path $passwordPath | Out-Null
    Write-Host '已建空的 openlist-readonly-password.txt，AI 把生成的只读账号强密码写进去（一行，不要带引号，不要回显）。'
}
$tokenPath = Join-Path $HandlerDir 'openlist-readonly-token.txt'
if (-not (Test-Path -LiteralPath $tokenPath)) {
    New-Item -ItemType File -Path $tokenPath | Out-Null
}
# icacls 必须查返回值并回读 ACL 再报成功：旧版不查返回值，收紧失败也报成功（盲测实测）。
$currentSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
foreach ($secretPath in @($passwordPath, $tokenPath)) {
    # 提权（管理员）会话建的文件会带 Administrators 组附加 ACE，回读守卫会假失败
    # （盲测实测手动清 ACE 才过）；收紧时一并移除该组 ACE 再回读。
    $icaclsOut = & icacls $secretPath /inheritance:r /grant:r "*${currentSid}:F" /remove:g "*S-1-5-32-544" 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "收紧权限失败（icacls 退出码 $LASTEXITCODE）：$secretPath $icaclsOut"
    }
    $acl = Get-Acl -LiteralPath $secretPath
    if (-not $acl.AreAccessRulesProtected) {
        throw "回读 ACL 发现仍继承父目录权限，收紧未生效：$secretPath"
    }
    $allowed = @($acl.Access | Where-Object { $_.AccessControlType -eq 'Allow' } |
        ForEach-Object { $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value })
    $extra = @($allowed | Where-Object { $_ -ne $currentSid -and $_ -ne 'S-1-5-18' })
    if ($extra.Count -gt 0) {
        throw "回读 ACL 发现当前用户/SYSTEM 之外仍有放行主体（$($extra -join ', ')）：$secretPath"
    }
}
Write-Host '只读账号密码与 token 缓存文件权限已收紧为仅当前用户（已回读 ACL 验证）。'

# 5. 回读验证
$check = (Get-ItemProperty -Path $commandKey).'(Default)'
if ($check -ne $command) { throw "协议注册回读不一致：$check" }
Write-Host '安装完成。下一步按主文档验收清单逐项实测。'
