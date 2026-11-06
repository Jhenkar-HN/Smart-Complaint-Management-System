# stop_all.ps1 - Gracefully stop FastAPI backend and MongoDB services

$ErrorActionPreference = "Continue"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host "=========================================================="
Write-Host "  Stopping Smart Campus System Services"
Write-Host "=========================================================="

# 1. Stop FastAPI Backend (Port 8000)
Write-Host "[*] Stopping FastAPI backend..."
$pidFile = Join-Path $ScriptDir ".api.pid"
if (Test-Path $pidFile) {
    try {
        $savedPid = Get-Content $pidFile -ErrorAction SilentlyContinue
        if ($savedPid) {
            $p = Get-Process -Id $savedPid -ErrorAction SilentlyContinue
            if ($p) {
                Stop-Process -Id $savedPid -Force -ErrorAction SilentlyContinue
                Write-Host "[OK] Stopped FastAPI backend process (PID $savedPid)."
            }
        }
    } catch {}
    Remove-Item -Path $pidFile -Force -ErrorAction SilentlyContinue
}

# Also ensure anything listening on port 8000 is stopped
try {
    $connections = Get-NetTCPConnection -LocalPort 8000 -ErrorAction SilentlyContinue
    if ($connections) {
        $pids = $connections | Select-Object -ExpandProperty OwningProcess -Unique
        foreach ($p in $pids) {
            if ($p -gt 0) {
                Stop-Process -Id $p -Force -ErrorAction SilentlyContinue
                Write-Host "[OK] Stopped process on port 8000 (PID $p)."
            }
        }
    }
} catch {}

# 2. Stop MongoDB
Write-Host "[*] Stopping MongoDB..."
$mongoService = Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^mongo' -and $_.Status -eq 'Running' } | Select-Object -First 1
if ($mongoService) {
    try {
        Stop-Service -Name $mongoService.Name
        Write-Host "[OK] Stopped MongoDB Windows service '$($mongoService.Name)'."
    } catch {
        Write-Host "[!] Could not stop the MongoDB service (this may need an Administrator terminal)."
    }
}
$mongoProcs = Get-Process mongod -ErrorAction SilentlyContinue
if ($mongoProcs) {
    foreach ($m in $mongoProcs) {
        Stop-Process -Id $m.Id -Force -ErrorAction SilentlyContinue
        Write-Host "[OK] Stopped MongoDB process (PID $($m.Id))."
    }
} else {
    Write-Host "[INFO] MongoDB is not running."
}

# 3. Final Verification
Start-Sleep -Seconds 1
$apiListening = $false
try {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $tcp.Connect("127.0.0.1", 8000)
    $apiListening = $tcp.Connected
    $tcp.Close()
} catch {}

$mongoListening = $false
try {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $tcp.Connect("127.0.0.1", 27017)
    $mongoListening = $tcp.Connected
    $tcp.Close()
} catch {}

Write-Host "----------------------------------------------------------"
if (-not $apiListening -and -not $mongoListening) {
    Write-Host "[OK] All managed services (API, MongoDB) stopped successfully."
} else {
    if ($apiListening) { Write-Host "[!] Warning: Port 8000 is still active." }
    if ($mongoListening) { Write-Host "[!] Warning: Port 27017 is still active." }
}
Write-Host "=========================================================="

