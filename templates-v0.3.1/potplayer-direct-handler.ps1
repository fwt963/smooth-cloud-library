# potplayer-direct-handler.ps1 - 私人影库方案 v0.3.1.1 模板
# 作用：接住 potplayerdirect:// 链接，经本机 OpenList 换 115 CDN 直链，
#       用固定 UA 启动 PotPlayer 直连播放；换链失败自动回退到挂载盘符路径。
# 链接格式：
#   potplayerdirect://play?path=<URL编码的Windows路径>     换链并播放
#   potplayerdirect://prefetch?path=<URL编码的Windows路径> 只换链进缓存，不播放（预取开关用）
# 配置：同目录 handler-config.json（见 handler-config.example.json）
# 注意：本文件含中文，保存时须为 UTF-8 带 BOM，否则 Windows PowerShell 5.1 会按 GBK 解码乱码。
param([string]$Url)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Write-Log([string]$Message) {
    try {
        $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
    } catch { }
}

function Read-Config {
    $configPath = Join-Path $ScriptDir 'handler-config.json'
    if (-not (Test-Path -LiteralPath $configPath)) {
        throw "找不到配置文件 handler-config.json（应在 handler 脚本同目录）"
    }
    $raw = [System.IO.File]::ReadAllText($configPath, [System.Text.Encoding]::UTF8)
    return ($raw | ConvertFrom-Json)
}

function Start-PotPlayer([string]$Target, [string]$UserAgent) {
    # 目标可能是直链 URL（含 & 等字符）或本地路径，一律加引号；
    # /user_agent 必须与换链时用的 UA 完全一致，115 直链按换链 UA 签发，不一致返回 403。
    $args = '"{0}" /user_agent="{1}"' -f $Target, $UserAgent
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $script:Config.PotPlayerPath
    $psi.Arguments = $args
    $psi.UseShellExecute = $false
    [void][System.Diagnostics.Process]::Start($psi)
}

function ConvertTo-OpenListPath([string]$WindowsPath) {
    # Y:\电影\某片.mkv -> /115/电影/某片.mkv
    $drive = $script:Config.MountDrive.TrimEnd('\')
    if (-not $WindowsPath.StartsWith($drive, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "文件不在挂载盘符 $drive 下：$WindowsPath"
    }
    $relative = $WindowsPath.Substring($drive.Length).TrimStart('\')
    $mount = $script:Config.OpenListMountPath.TrimEnd('/')
    return ($mount + '/' + ($relative -replace '\\', '/'))
}

function Get-CachedLink([string]$OpenListPath) {
    if (-not (Test-Path -LiteralPath $script:CachePath)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($script:CachePath, [System.Text.Encoding]::UTF8)
        $cache = $raw | ConvertFrom-Json
        $entry = $cache.$OpenListPath
        if ($null -eq $entry) { return $null }
        $expires = [datetime]::Parse($entry.expires)
        if ((Get-Date) -lt $expires) { return [string]$entry.url }
        return $null
    } catch {
        Write-Log "读缓存失败（忽略，重新换链）：$($_.Exception.Message)"
        return $null
    }
}

function Save-CachedLink([string]$OpenListPath, [string]$DirectUrl) {
    try {
        $cache = [ordered]@{}
        if (Test-Path -LiteralPath $script:CachePath) {
            $raw = [System.IO.File]::ReadAllText($script:CachePath, [System.Text.Encoding]::UTF8)
            $old = $raw | ConvertFrom-Json
            foreach ($prop in $old.PSObject.Properties) {
                # 顺手清掉已过期条目，缓存文件不无限涨
                if ((Get-Date) -lt [datetime]::Parse($prop.Value.expires)) {
                    $cache[$prop.Name] = $prop.Value
                }
            }
        }
        $cache[$OpenListPath] = [ordered]@{
            url     = $DirectUrl
            expires = (Get-Date).AddMinutes([int]$script:Config.CacheTtlMinutes).ToString('o')
        }
        $json = $cache | ConvertTo-Json -Depth 4
        [System.IO.File]::WriteAllText($script:CachePath, $json, (New-Object System.Text.UTF8Encoding($false)))
    } catch {
        Write-Log "写缓存失败（不影响播放）：$($_.Exception.Message)"
    }
}

function Get-OpenListToken([bool]$ForceRefresh) {
    $tokenPath = Join-Path $ScriptDir $script:Config.OpenListTokenFile
    if (-not $ForceRefresh -and (Test-Path -LiteralPath $tokenPath)) {
        $cached = ([System.IO.File]::ReadAllText($tokenPath, [System.Text.Encoding]::UTF8)).Trim()
        if ($cached) { return $cached }
    }
    # 只读账号登录换 JWT。注意：OpenList 设置页的永久令牌等同 admin 权限，绝不能用；
    # 普通用户只有登录 JWT（默认有效期 48 小时），过期后靠这里用只读账号自动重登。
    $passwordPath = Join-Path $ScriptDir $script:Config.OpenListPasswordFile
    if (-not (Test-Path -LiteralPath $passwordPath)) {
        throw "找不到只读账号密码文件 $($script:Config.OpenListPasswordFile)"
    }
    $password = ([System.IO.File]::ReadAllText($passwordPath, [System.Text.Encoding]::UTF8)).Trim()
    if (-not $password) { throw '只读账号密码文件为空，请按主文档填入只读账号密码' }
    $loginUrl = $script:Config.OpenListBaseUrl.TrimEnd('/') + '/api/auth/login'
    $loginBody = @{ username = $script:Config.OpenListUsername; password = $password; otp_code = '' } | ConvertTo-Json -Compress
    $loginBytes = [System.Text.Encoding]::UTF8.GetBytes($loginBody)
    $loginResp = Invoke-RestMethod -Uri $loginUrl -Method Post -Body $loginBytes `
        -ContentType 'application/json; charset=utf-8' -UserAgent $script:Config.UserAgent `
        -TimeoutSec ([int]$script:Config.ApiTimeoutSeconds)
    if ($loginResp.code -ne 200 -or -not $loginResp.data.token) {
        throw "只读账号登录失败 code=$($loginResp.code) message=$($loginResp.message)"
    }
    $token = [string]$loginResp.data.token
    [System.IO.File]::WriteAllText($tokenPath, $token, (New-Object System.Text.UTF8Encoding($false)))
    Write-Log '只读账号登录成功，已刷新 token 缓存'
    return $token
}

function Invoke-FsGet([string]$OpenListPath, [string]$Token) {
    $apiUrl = $script:Config.OpenListBaseUrl.TrimEnd('/') + '/api/fs/get'
    $body = @{ path = $OpenListPath; password = '' } | ConvertTo-Json -Compress
    $headers = @{ 'Authorization' = $Token }
    # body 含中文路径，必须显式按 UTF-8 字节发送，否则 PowerShell 5.1 可能按系统编码发导致路径对不上
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($body)
    return Invoke-RestMethod -Uri $apiUrl -Method Post -Headers $headers `
        -Body $bodyBytes -ContentType 'application/json; charset=utf-8' `
        -UserAgent $script:Config.UserAgent `
        -TimeoutSec ([int]$script:Config.ApiTimeoutSeconds)
}

function Request-DirectLink([string]$OpenListPath) {
    try {
        $resp = Invoke-FsGet $OpenListPath (Get-OpenListToken $false)
    } catch {
        $status = $null
        if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
        if ($status -ne 401) { throw }
        Write-Log 'token 已过期（401），自动重新登录只读账号后重试一次'
        $resp = Invoke-FsGet $OpenListPath (Get-OpenListToken $true)
    }
    if ($resp.code -eq 401) {
        Write-Log 'token 已过期（code=401），自动重新登录只读账号后重试一次'
        $resp = Invoke-FsGet $OpenListPath (Get-OpenListToken $true)
    }
    if ($resp.code -ne 200) {
        throw "OpenList 返回 code=$($resp.code) message=$($resp.message)"
    }
    $rawUrl = [string]$resp.data.raw_url
    if ([string]::IsNullOrWhiteSpace($rawUrl)) {
        throw 'OpenList 未返回 raw_url（只读账号权限不足或该文件不支持直链）'
    }
    if ($rawUrl -match '^https?://(127\.0\.0\.1|localhost)(:\d+)?/(p|d)/') {
        throw 'raw_url 是 OpenList 本机代理地址而非 115 CDN 直链，请检查该存储是否误开了 Web 代理'
    }
    return $rawUrl
}

# ---- 主流程 ----
$script:Config = $null
$script:LogPath = Join-Path $ScriptDir 'handler.log'
$script:CachePath = Join-Path $ScriptDir 'direct-link-cache.json'
$windowsPath = $null
$mode = 'play'

try {
    $script:Config = Read-Config
    if ($script:Config.LogFile) { $script:LogPath = Join-Path $ScriptDir $script:Config.LogFile }
    if ($script:Config.CacheFile) { $script:CachePath = Join-Path $ScriptDir $script:Config.CacheFile }

    if ([string]::IsNullOrWhiteSpace($Url)) { throw '没有收到链接参数' }
    # potplayerdirect://play?path=...
    $uri = [Uri]$Url
    $mode = $uri.Host
    if ($mode -notin @('play', 'prefetch')) { $mode = 'play' }
    $query = $uri.Query.TrimStart('?')
    foreach ($pair in ($query -split '&')) {
        $kv = $pair -split '=', 2
        if ($kv[0] -eq 'path' -and $kv.Count -eq 2) {
            $windowsPath = [Uri]::UnescapeDataString($kv[1])
        }
    }
    if ([string]::IsNullOrWhiteSpace($windowsPath)) { throw "链接里没有 path 参数：$Url" }
    $windowsPath = $windowsPath.TrimEnd('\')
    Write-Log "收到请求 mode=$mode path=$windowsPath"

    $openListPath = ConvertTo-OpenListPath $windowsPath
    $directUrl = Get-CachedLink $openListPath
    if ($directUrl) {
        Write-Log "命中直链缓存：$openListPath"
    } else {
        $directUrl = Request-DirectLink $openListPath
        Save-CachedLink $openListPath $directUrl
        Write-Log "换链成功：$openListPath"
    }

    if ($mode -eq 'prefetch') {
        Write-Log '预取完成，不启动播放器'
        exit 0
    }
    Start-PotPlayer $directUrl $script:Config.UserAgent
    Write-Log '已用直链启动 PotPlayer'
    exit 0
}
catch {
    $reason = $_.Exception.Message
    Write-Log "直连失败：$reason"
    if ($mode -eq 'prefetch') { exit 1 }
    # 失败自动回退：改走挂载盘符路径播放，不让用户手动点另一个按钮
    if ($windowsPath -and $script:Config -and (Test-Path -LiteralPath $windowsPath)) {
        try {
            Start-PotPlayer $windowsPath $script:Config.UserAgent
            Write-Log "已回退挂载路径播放：$windowsPath"
            if ($script:Config.ShowFallbackNotice) {
                # 弹窗单独包 try：弹窗抛异常不能污染日志误报「回退也失败」（回退播放已成功）
                try {
                    Add-Type -AssemblyName System.Windows.Forms
                    [void][System.Windows.Forms.MessageBox]::Show(
                        "直连播放失败，已改走挂载路径播放（拖动可能较慢）。这是预期回退，不是故障。`n原因：$reason`n详情见 handler.log",
                        '私人影库', 'OK', 'Warning')
                } catch {
                    Write-Log "回退提示弹窗失败（不影响播放）：$($_.Exception.Message)"
                }
            }
            exit 0
        } catch {
            Write-Log "回退也失败：$($_.Exception.Message)"
        }
    }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show(
            "播放失败：$reason`n详情见 handler 同目录的 handler.log",
            '私人影库', 'OK', 'Error')
    } catch {
        Write-Log "失败提示弹窗失败：$($_.Exception.Message)"
    }
    exit 1
}
