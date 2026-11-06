# reset_demo.ps1 - Put the system back to the known demo state: reseed MySQL, clear MongoDB and
# remove uploaded photos. A backup is taken first. The seed is fixed, so every reset gives the
# same complaints with the same IDs.
#
# Usage: .\reset_demo.ps1              Reseed. Works while the API is running.
#        .\reset_demo.ps1 -Rebuild     Also recreate the whole database from the sql\ files (use after
#                                      changing a .sql file). Stops the API, which must then be restarted.
#        .\reset_demo.ps1 -SkipBackup  Do not take the automatic backup.

param(
    [switch]$Rebuild,
    [switch]$SkipBackup
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "scripts\common.ps1")

$config = Import-ProjectEnv

Write-Host "=========================================================="
Write-Host "  Resetting Smart Campus demo data"
Write-Host "=========================================================="

if (-not $SkipBackup) {
    & (Join-Path $PSScriptRoot "backup.ps1")
    Write-Host ""
}

# 1. Optional: recreate the database objects from the SQL files
if ($Rebuild) {
    Stop-ApiServer | Out-Null
    $mysql = Find-MySqlTool "mysql"
    $optionFile = New-MySqlOptionFile $config
    try {
        foreach ($name in 'schema', 'triggers', 'procedures', 'events', 'views', 'indexes', 'security') {
            Invoke-SqlFile $mysql $optionFile (Join-Path $script:ProjectRoot "sql\$name.sql")
            Write-Host "[OK] Applied sql\$name.sql"
        }
    } finally {
        Remove-Item $optionFile -Force -ErrorAction SilentlyContinue
    }
}

# 2. Reseed MySQL
Write-Host "[*] Seeding MySQL..."
$seedOutput = & $script:PythonExe (Join-Path $script:ProjectRoot "sql\seed.py")
if ($LASTEXITCODE -ne 0) {
    $seedOutput | Write-Host
    throw "Seeding failed. Is MySQL running, and is MYSQL_ROOT_PASSWORD in .env correct?"
}
Write-Host "[OK] MySQL reseeded"

# 3. Clear MongoDB
Write-Host "[*] Clearing MongoDB collections..."
& $script:PythonExe (Join-Path $script:ProjectRoot "scripts\mongo_tools.py") clear
if ($LASTEXITCODE -ne 0) { throw "Could not clear MongoDB. Is it running? Try .\start_all.ps1 first." }
Write-Host "[OK] MongoDB cleared"

# 4. Remove uploaded photos and the local attachment index. Complaint IDs restart from 1 after a
#    reseed, so old photo records would otherwise attach themselves to new complaints.
$uploads = Join-Path $script:ProjectRoot "backend\uploads"
if (Test-Path $uploads) {
    Get-ChildItem $uploads -File | Where-Object { $_.Name -ne ".gitkeep" } | Remove-Item -Force
}
Write-Host "[OK] Uploaded photos removed"

Write-Host ""
Write-Host "=========================================================="
Write-Host "  Demo credentials (password for all: password123)"
Write-Host "=========================================================="
Write-Host "  Admin      admin@rvce.edu.in"
Write-Host "  Authority  hod.cse@rvce.edu.in"
Write-Host "  Staff      ramesh.m@rvce.edu.in"
Write-Host "  Faculty    priya.sharma@rvce.edu.in"
Write-Host "  Student    rahul.k@rvce.edu.in"
Write-Host "=========================================================="
if ($Rebuild) {
    Write-Host "[!] The API was stopped for the rebuild. Start it with: .\start_all.ps1"
}
