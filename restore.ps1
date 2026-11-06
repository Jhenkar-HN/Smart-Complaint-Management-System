# restore.ps1 - Restore a backup made by backup.ps1. Replaces the current MySQL database,
# MongoDB collections and uploaded photos.
#
# Usage: .\restore.ps1                               (latest backup, asks for confirmation)
#        .\restore.ps1 -BackupDir backups\<stamp>
#        .\restore.ps1 -BackupDir backups\<stamp> -Force   (no confirmation)

param(
    [string]$BackupDir,
    [switch]$Force
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "scripts\common.ps1")

$config = Import-ProjectEnv
if (-not $BackupDir) {
    $latest = Get-ChildItem (Join-Path $script:ProjectRoot "backups") -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if (-not $latest) { throw "No backups found in backups\" }
    $BackupDir = $latest.FullName
}
$BackupDir = (Resolve-Path $BackupDir).Path
$dumpFile = Join-Path $BackupDir "mysql.sql"
if (-not (Test-Path $dumpFile)) { throw "$dumpFile not found. Is this a backup folder?" }

Write-Host "=========================================================="
Write-Host "  Restore from: $BackupDir"
Write-Host "  This REPLACES the current MySQL database, MongoDB data and photos."
Write-Host "=========================================================="
if (-not $Force) {
    $answer = Read-Host "Type RESTORE to continue"
    if ($answer -ne "RESTORE") {
        Write-Host "Cancelled. Nothing was changed."
        exit 0
    }
}

$apiWasRunning = Stop-ApiServer

# 1. MySQL
$mysql = Find-MySqlTool "mysql"
$optionFile = New-MySqlOptionFile $config
try {
    Invoke-SqlFile $mysql $optionFile $dumpFile
} finally {
    Remove-Item $optionFile -Force -ErrorAction SilentlyContinue
}
Write-Host "[OK] MySQL restored (tables, routines, triggers, events)"

# 2. MongoDB
$mongoDir = Join-Path $BackupDir "mongo"
if (Test-Path $mongoDir) {
    if (Get-ChildItem $mongoDir -Filter "*.json" -File -ErrorAction SilentlyContinue) {
        & $script:PythonExe (Join-Path $script:ProjectRoot "scripts\mongo_tools.py") import $mongoDir
        if ($LASTEXITCODE -ne 0) { throw "MongoDB import failed. Is MongoDB running?" }
    } else {
        $mongorestore = Get-Command mongorestore -ErrorAction SilentlyContinue
        if (-not $mongorestore) { throw "This backup was made with mongodump, but mongorestore is not installed." }
        $uri = if ($config['MONGODB_URI']) { $config['MONGODB_URI'] } else { 'mongodb://localhost:27017' }
        & $mongorestore.Source "--uri=$uri" --drop $mongoDir
        if ($LASTEXITCODE -ne 0) { throw "mongorestore failed (exit code $LASTEXITCODE)" }
    }
    Write-Host "[OK] MongoDB restored"
}

# 3. Uploaded photos
$backupUploads = Join-Path $BackupDir "uploads"
if (Test-Path $backupUploads) {
    $uploads = Join-Path $script:ProjectRoot "backend\uploads"
    New-Item -ItemType Directory -Force -Path $uploads | Out-Null
    Get-ChildItem $uploads -File | Where-Object { $_.Name -ne ".gitkeep" } | Remove-Item -Force
    Copy-Item -Path (Join-Path $backupUploads "*") -Destination $uploads -Recurse -Force
    Write-Host "[OK] Photos restored"
}

Write-Host "----------------------------------------------------------"
Write-Host "[+] Restore complete."
if ($apiWasRunning) {
    Write-Host "    Start the API again with: .\start_all.ps1"
}
