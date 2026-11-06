# common.ps1 - Helpers shared by reset_demo.ps1, backup.ps1 and restore.ps1. Dot-source this file.

$script:ProjectRoot = Split-Path -Parent $PSScriptRoot
$script:PythonExe = Join-Path $script:ProjectRoot "backend\venv\Scripts\python.exe"

function Import-ProjectEnv {
    # Read .env into a hashtable (values are not printed anywhere)
    $envFile = Join-Path $script:ProjectRoot ".env"
    if (-not (Test-Path $envFile)) {
        throw ".env not found. Copy .env.example to .env and fill it in first."
    }
    $values = @{}
    foreach ($line in Get-Content $envFile) {
        if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$') {
            $values[$Matches[1]] = $Matches[2].Trim().Trim('"')
        }
    }
    return $values
}

function Find-MySqlTool([string]$Name) {
    # Prefer the client that matches the running server, then PATH, then the newest install
    $service = Get-CimInstance Win32_Service -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like 'MySQL*' -and $_.State -eq 'Running' } | Select-Object -First 1
    if ($service -and $service.PathName -match '^"?([^"]*)\\bin\\mysqld') {
        $candidate = Join-Path $Matches[1] "bin\$Name.exe"
        if (Test-Path $candidate) { return $candidate }
    }
    $onPath = Get-Command $Name -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    $installed = Get-ChildItem "C:\Program Files\MySQL\MySQL Server *\bin\$Name.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1
    if ($installed) { return $installed.FullName }
    throw "$Name.exe not found. Add the MySQL bin folder to PATH."
}

function New-MySqlOptionFile([hashtable]$Config) {
    # Keeps the root password out of command lines. Caller must delete the file.
    $path = Join-Path $env:TEMP ("campus_my_" + [guid]::NewGuid().ToString("N") + ".cnf")
    $password = ($Config['MYSQL_ROOT_PASSWORD'] -replace '\\', '\\') -replace '"', '\"'
    $mysqlHost = if ($Config['MYSQL_HOST']) { $Config['MYSQL_HOST'] } else { 'localhost' }
    $port = if ($Config['MYSQL_PORT']) { $Config['MYSQL_PORT'] } else { '3306' }
    $content = "[client]`nuser=root`npassword=`"$password`"`nhost=$mysqlHost`nport=$port`ndefault-character-set=utf8mb4`n"
    [IO.File]::WriteAllText($path, $content, (New-Object Text.UTF8Encoding($false)))
    return $path
}

function Invoke-SqlFile([string]$MySql, [string]$OptionFile, [string]$SqlFile) {
    $sqlPath = (Resolve-Path $SqlFile).Path -replace '\\', '/'
    & $MySql "--defaults-extra-file=$OptionFile" --execute="source $sqlPath" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Failed running $SqlFile (mysql exit code $LASTEXITCODE)" }
}

function Stop-ApiServer {
    # Dropping the database breaks the API's pooled connections, so it must restart afterwards
    $connections = Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue
    if ($connections) {
        foreach ($processId in ($connections.OwningProcess | Select-Object -Unique)) {
            Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
        }
        Write-Host "[OK] Stopped the API on port 8000. Run .\start_all.ps1 to start it again."
        return $true
    }
    return $false
}
