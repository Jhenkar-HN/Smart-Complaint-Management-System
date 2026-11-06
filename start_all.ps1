# start_all.ps1 - Start MongoDB, verify MySQL & event scheduler, start API on 0.0.0.0:8000, and print health check

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host "=========================================================="
Write-Host "  Starting Smart Campus System Services"
Write-Host "=========================================================="

# 1. Start MongoDB
Write-Host "[*] Checking MongoDB status..."
$mongoBin = "C:\Users\jhenk\mongodb\bin\mongod.exe"
if (-not (Test-Path $mongoBin)) {
    $cmd = Get-Command mongod -ErrorAction SilentlyContinue
    if ($cmd) {
        $mongoBin = $cmd.Source
    }
}

$mongoData = "C:\Users\jhenk\mongodb\data"
$mongoLog = "C:\Users\jhenk\mongodb\mongod.log"

$mongoPortOpen = $false
try {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $tcp.Connect("127.0.0.1", 27017)
    $mongoPortOpen = $tcp.Connected
    $tcp.Close()
} catch {
    $mongoPortOpen = $false
}

if ($mongoPortOpen) {
    Write-Host "[OK] MongoDB is already running on port 27017."
} else {
    Write-Host "[*] Launching MongoDB via WMI (detached process)..."
    $mongoCmd = "`"$mongoBin`" --dbpath `"$mongoData`" --logpath `"$mongoLog`" --logappend --bind_ip 127.0.0.1,::1 --port 27017"
    $wmiRes = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $mongoCmd }
    if ($wmiRes.ReturnValue -ne 0) {
        # Fallback to Start-Process
        Start-Process -FilePath $mongoBin -ArgumentList "--dbpath `"$mongoData`" --logpath `"$mongoLog`" --logappend --bind_ip 127.0.0.1,::1 --port 27017" -WindowStyle Hidden
    }

    # Wait up to 10 seconds for MongoDB port to open
    $waited = 0
    while (-not $mongoPortOpen -and ($waited -lt 20)) {
        Start-Sleep -Milliseconds 500
        $waited++
        try {
            $tcp = New-Object System.Net.Sockets.TcpClient
            $tcp.Connect("127.0.0.1", 27017)
            $mongoPortOpen = $tcp.Connected
            $tcp.Close()
        } catch {
            $mongoPortOpen = $false
        }
    }

    if ($mongoPortOpen) {
        Write-Host "[OK] MongoDB started successfully and listening on 127.0.0.1:27017."
    } else {
        Write-Host "[!] Warning: MongoDB did not respond on port 27017 within 10 seconds."
    }
}

# 2. Confirm MySQL and Event Scheduler
Write-Host "[*] Verifying MySQL connection and Event Scheduler..."
$pythonExe = Join-Path $ScriptDir "backend\venv\Scripts\python.exe"
$schedulerScript = Join-Path $ScriptDir "backend\app\check_mysql_scheduler.py"

& $pythonExe $schedulerScript
if ($LASTEXITCODE -ne 0) {
    Write-Host "[!] Error: Failed to verify MySQL or Event Scheduler. Please confirm MySQL service is running."
    exit 1
}

# 3. Start API on 0.0.0.0:8000
Write-Host "[*] Checking FastAPI backend on port 8000..."
$apiPortOpen = $false
try {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $tcp.Connect("127.0.0.1", 8000)
    $apiPortOpen = $tcp.Connected
    $tcp.Close()
} catch {
    $apiPortOpen = $false
}

if ($apiPortOpen) {
    Write-Host "[OK] API server is already listening on port 8000."
} else {
    Write-Host "[*] Activating virtual environment and starting API on 0.0.0.0:8000..."
    $backendDir = Join-Path $ScriptDir "backend"
    $apiCmd = "`"$pythonExe`" -m uvicorn app.main:app --host 0.0.0.0 --port 8000"
    $apiProcRes = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
        CommandLine = $apiCmd
        CurrentDirectory = $backendDir
    }

    if ($apiProcRes.ProcessId) {
        $pidFile = Join-Path $ScriptDir ".api.pid"
        Set-Content -Path $pidFile -Value $apiProcRes.ProcessId
    }

    # Wait up to 15 seconds for API health endpoint
    Write-Host "[*] Waiting for API to be ready..."
    $waited = 0
    $healthOk = $false
    while ((-not $healthOk) -and ($waited -lt 30)) {
        Start-Sleep -Milliseconds 500
        $waited++
        try {
            $resp = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health" -Method Get -TimeoutSec 2 -ErrorAction SilentlyContinue
            if ($resp -and ($resp.status -eq "healthy")) {
                $healthOk = $true
            }
        } catch {
            $healthOk = $false
        }
    }
}

# 4. Print Health Check
Write-Host "=========================================================="
Write-Host "  Service Health Check"
Write-Host "=========================================================="
try {
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health" -Method Get -TimeoutSec 5
    Write-Host "[OK] Health Check Response:"
    Write-Host ($health | ConvertTo-Json -Depth 4)
    Write-Host ""
    Write-Host "[+] System is ready!"
    Write-Host "    API Root:    http://localhost:8000"
    Write-Host "    Swagger UI:  http://localhost:8000/docs"
    Write-Host "    Health:      http://localhost:8000/health"
} catch {
    Write-Host "[!] Could not fetch health check: $_"
    exit 1
}
