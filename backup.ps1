# backup.ps1 - Back up MySQL, MongoDB and uploaded photos into backups\<timestamp>\
#
# Usage: .\backup.ps1

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "scripts\common.ps1")

$config = Import-ProjectEnv
$database = if ($config['MYSQL_DATABASE']) { $config['MYSQL_DATABASE'] } else { 'campus_complaint_db' }
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$target = Join-Path $script:ProjectRoot "backups\$stamp"
New-Item -ItemType Directory -Force -Path $target | Out-Null

Write-Host "=========================================================="
Write-Host "  Backup: $target"
Write-Host "=========================================================="

# 1. MySQL: schema, data, routines, triggers and events
$mysqldump = Find-MySqlTool "mysqldump"
$optionFile = New-MySqlOptionFile $config
try {
    $dumpFile = Join-Path $target "mysql.sql"
    & $mysqldump "--defaults-extra-file=$optionFile" --routines --triggers --events --single-transaction --add-drop-database --databases $database "--result-file=$dumpFile"
    if ($LASTEXITCODE -ne 0) { throw "mysqldump failed (exit code $LASTEXITCODE)" }
} finally {
    Remove-Item $optionFile -Force -ErrorAction SilentlyContinue
}
Write-Host ("[OK] MySQL: mysql.sql ({0:N0} KB)" -f ((Get-Item $dumpFile).Length / 1KB))

# 2. MongoDB: mongodump if installed, otherwise a Python JSON export
$mongoDir = Join-Path $target "mongo"
$mongodump = Get-Command mongodump -ErrorAction SilentlyContinue
if ($mongodump) {
    $uri = if ($config['MONGODB_URI']) { $config['MONGODB_URI'] } else { 'mongodb://localhost:27017' }
    $mongoDb = if ($config['MONGODB_DATABASE']) { $config['MONGODB_DATABASE'] } else { 'campus_complaint_logs' }
    & $mongodump.Source "--uri=$uri" "--db=$mongoDb" "--out=$mongoDir"
    if ($LASTEXITCODE -ne 0) { throw "mongodump failed (exit code $LASTEXITCODE)" }
    Write-Host "[OK] MongoDB: mongo\ (mongodump)"
} else {
    Write-Host "[*] mongodump not found, exporting MongoDB to JSON with Python..."
    & $script:PythonExe (Join-Path $script:ProjectRoot "scripts\mongo_tools.py") export $mongoDir
    if ($LASTEXITCODE -ne 0) { throw "MongoDB export failed. Is MongoDB running?" }
    Write-Host "[OK] MongoDB: mongo\ (JSON)"
}

# 3. Uploaded photos (the database only stores their names)
$uploads = Join-Path $script:ProjectRoot "backend\uploads"
if (Test-Path $uploads) {
    Copy-Item -Path $uploads -Destination (Join-Path $target "uploads") -Recurse
    $photoCount = (Get-ChildItem (Join-Path $target "uploads") -File | Where-Object { $_.Extension -match '^\.(jpg|jpeg|png)$' }).Count
    Write-Host "[OK] Photos: $photoCount file(s)"
}

Write-Host "----------------------------------------------------------"
Write-Host "[+] Backup complete: backups\$stamp"
Write-Host "    Restore with: .\restore.ps1 -BackupDir backups\$stamp"
