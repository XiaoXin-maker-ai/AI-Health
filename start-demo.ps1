<#
    一键启动 / 关闭 演示环境
    用法：
        .\start-demo.ps1          # 启动后端 + 公网隧道，并打印新地址
        .\start-demo.ps1 -Stop    # 关掉隧道和后端
#>
param([switch]$Stop)

$ErrorActionPreference = 'SilentlyContinue'

$root    = Split-Path -Parent $MyInvocation.MyCommand.Path
$backend = Join-Path $root 'diabetes_assistant'
$py      = Join-Path $backend '.venv\Scripts\python.exe'
$cpolar  = 'D:\cpolar.exe'
$appLog  = Join-Path $env:TEMP 'app8000.out.log'
$appErr  = Join-Path $env:TEMP 'app8000.err.log'
$tunLog  = Join-Path $env:TEMP 'cpolar_tunnel.log'
$tunErr  = Join-Path $env:TEMP 'cpolar_tunnel.err.log'

function Get-TunnelUrl {
    # 优先看脚本自己的日志，找不到就扫描临时目录里所有 cpolar 日志，取最新的那条
    $paths = @($tunLog) + @(Get-ChildItem -Path (Join-Path $env:TEMP 'cpolar*.log') -File |
        Select-Object -ExpandProperty FullName)
    $paths = $paths | Where-Object { $_ } | Select-Object -Unique

    $best = $null
    $bestTime = [datetime]::MinValue
    foreach ($p in $paths) {
        if (-not (Test-Path $p)) { continue }
        $m = Select-String -Path $p -Pattern 'Tunnel established at (https://[^\s"]+)' | Select-Object -Last 1
        if ($m) {
            $t = (Get-Item $p).LastWriteTime
            if ($t -gt $bestTime) {
                $bestTime = $t
                $best = $m.Matches[0].Groups[1].Value
            }
        }
    }
    return $best
}

function Test-AppListening {
    [bool](Get-NetTCPConnection -LocalPort 8000 -State Listen)
}

if ($Stop) {
    Get-CimInstance Win32_Process -Filter "Name='cpolar.exe'" |
        Where-Object { $_.CommandLine -match 'http\s+8000' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Get-CimInstance Win32_Process -Filter "Name='python.exe'" |
        Where-Object { $_.CommandLine -match 'main\.py' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Write-Host '已关闭后端与隧道。' -ForegroundColor Yellow
    return
}

# 1. 后端
if (Test-AppListening) {
    Write-Host '[1/2] 8000 已在监听，跳过启动' -ForegroundColor DarkGray
} else {
    Write-Host '[1/2] 启动 FastAPI（首次可能要一两分钟）...' -ForegroundColor Cyan
    Start-Process -FilePath $py -ArgumentList 'main.py' -WorkingDirectory $backend -WindowStyle Hidden `
        -RedirectStandardOutput $appLog -RedirectStandardError $appErr
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Seconds 3
        if (Test-AppListening) {
            Write-Host "      后端就绪，约 $($i * 3) 秒" -ForegroundColor DarkGray
            break
        }
    }
}
if (-not (Test-AppListening)) {
    Write-Host "后端没起来，看日志：$appErr" -ForegroundColor Red
    return
}

# 2. 隧道
$running = Get-CimInstance Win32_Process -Filter "Name='cpolar.exe'" |
    Where-Object { $_.CommandLine -match 'http\s+8000' }

if ($running) {
    Write-Host '[2/2] 隧道已在运行' -ForegroundColor DarkGray
} else {
    Write-Host '[2/2] 启动公网隧道...' -ForegroundColor Cyan
    Remove-Item $tunLog -ErrorAction SilentlyContinue
    Start-Process -FilePath $cpolar -ArgumentList 'http', '8000', '--log=stdout' -WindowStyle Hidden `
        -RedirectStandardOutput $tunLog -RedirectStandardError $tunErr
    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Seconds 2
        if (Get-TunnelUrl) { break }
    }
}

# 3. 输出地址
$url = Get-TunnelUrl
Write-Host ''
if ($url) {
    Write-Host "公网地址：$url" -ForegroundColor Green
    Set-Clipboard $url
    Write-Host '（已复制到剪贴板，直接粘给别人就行）' -ForegroundColor DarkGray
} else {
    Write-Host "没拿到地址，看隧道日志：$tunLog" -ForegroundColor Red
}
