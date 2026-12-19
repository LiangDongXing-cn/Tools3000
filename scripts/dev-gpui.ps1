param(
    [switch]$Watch,
    [switch]$NoRestart
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$uiDir = Join-Path $root "src\ui_gpui"
$debugExe = Join-Path $uiDir "target\debug\Tools3000_GpuiHost.exe"
$distDir = Join-Path $root "deploy_dist"
$distExe = Join-Path $distDir "Tools3000_GpuiHost.exe"
$mainExe = Join-Path $distDir "Tools3000.exe"

function Build-And-Restart {
    Push-Location $uiDir
    try {
        & cargo build --bin Tools3000_GpuiHost
        $buildExit = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    if ($buildExit -ne 0) {
        Write-Host "[dev-gpui] Build failed; keep watching for next change..." -ForegroundColor Red
        return $false
    }
    if (-not (Test-Path -LiteralPath $debugExe)) {
        Write-Host "[dev-gpui] Missing $debugExe" -ForegroundColor Red
        return $false
    }
    if ($NoRestart) {
        Write-Host "[dev-gpui] Incremental debug build OK: $debugExe" -ForegroundColor Green
        return $true
    }
    $procs = Get-Process -Name "Tools3000*" -ErrorAction SilentlyContinue
    if ($procs) {
        $procs | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 700
    }
    Copy-Item -LiteralPath $debugExe -Destination $distExe -Force
    Start-Process -FilePath $mainExe -WorkingDirectory $distDir
    Write-Host "[dev-gpui] Restarted with fast debug build." -ForegroundColor Green
    return $true
}

if (-not $Watch) {
    [void](Build-And-Restart)
    exit 0
}

$watchDirs = @(
    (Join-Path $uiDir "gpui_host\src"),
    (Join-Path $root "src\ui_shared\settings_model\src"),
    (Join-Path $root "src\ui_shared\design_tokens\src"),
    (Join-Path $root "src\ui_shared\ipc_client\src"),
    (Join-Path $root "src\ui_shared\win32_shell\src"),
    (Join-Path $root "src\ui_shared\todo_engine\src")
)

function Get-LatestSourceTicks {
    $latest = [int64]0
    foreach ($dir in $watchDirs) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        Get-ChildItem -LiteralPath $dir -Recurse -File -Include *.rs,*.json,*.toml -ErrorAction SilentlyContinue | ForEach-Object {
            $t = $_.LastWriteTimeUtc.Ticks
            if ($t -gt $latest) { $latest = $t }
        }
    }
    return $latest
}

Write-Host "[dev-gpui] Watching GPUI sources (Ctrl+C to stop)..." -ForegroundColor Cyan
[void](Build-And-Restart)
$lastTicks = Get-LatestSourceTicks
while ($true) {
    Start-Sleep -Milliseconds 400
    $curTicks = Get-LatestSourceTicks
    if ($curTicks -gt $lastTicks) {
        Start-Sleep -Milliseconds 350
        $lastTicks = Get-LatestSourceTicks
        Write-Host "[dev-gpui] Change detected, rebuilding..." -ForegroundColor Yellow
        [void](Build-And-Restart)
        $lastTicks = Get-LatestSourceTicks
    }
}
