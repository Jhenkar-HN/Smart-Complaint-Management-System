# watch_db.ps1 - Live view of the complaint tables for the demo. Leave it running in a terminal
# beside the app: every few seconds it re-reads MySQL, so a complaint filed, assigned or closed
# on the phone shows up here, together with the history row the trigger wrote for it.
#
# Usage: .\watch_db.ps1              Refresh every 3 seconds
#        .\watch_db.ps1 -Seconds 5   Refresh every 5 seconds
#        .\watch_db.ps1 -Rows 10     Show 10 rows per table instead of 6
# Stop it with Ctrl+C.

param(
    [int]$Seconds = 3,
    [int]$Rows = 6
)

. (Join-Path $PSScriptRoot "scripts\common.ps1")

$config = Import-ProjectEnv
$mysql = Find-MySqlTool "mysql"
$database = if ($config['MYSQL_DATABASE']) { $config['MYSQL_DATABASE'] } else { 'campus_complaint_db' }
$optionFile = New-MySqlOptionFile $config

$query = @"
SELECT '1. complaint  (latest rows)' AS ``table``;
SELECT c.complaint_id AS id, r.name AS room, cc.name AS category, c.priority, c.status,
       c.escalation_level AS esc, DATE_FORMAT(c.created_at, '%d-%b %H:%i') AS created,
       LEFT(c.description, 38) AS description
FROM complaint c
JOIN room r ON r.room_id = c.room_id
JOIN complaint_category cc ON cc.category_id = c.category_id
ORDER BY c.complaint_id DESC LIMIT $Rows;

SELECT '2. status_history  (written by triggers)' AS ``table``;
SELECT h.history_id AS id, h.complaint_id AS complaint, COALESCE(h.old_status, '-') AS old_status,
       h.new_status, u.name AS changed_by, DATE_FORMAT(h.changed_at, '%H:%i:%s') AS at,
       LEFT(COALESCE(h.remarks, ''), 30) AS remarks
FROM status_history h JOIN users u ON u.user_id = h.changed_by
ORDER BY h.history_id DESC LIMIT $Rows;

SELECT '3. assignment  (written by assign_complaint procedure)' AS ``table``;
SELECT a.assignment_id AS id, a.complaint_id AS complaint, s.name AS staff, b.name AS assigned_by,
       a.is_active AS active, DATE_FORMAT(a.assigned_at, '%H:%i:%s') AS at
FROM assignment a JOIN users s ON s.user_id = a.staff_id JOIN users b ON b.user_id = a.assigned_by
ORDER BY a.assignment_id DESC LIMIT $Rows;
"@

try {
    while ($true) {
        $output = & $mysql "--defaults-extra-file=$optionFile" --table --database=$database --execute=$query 2>&1
        Clear-Host
        Write-Host ("LIVE: $database   (refreshes every $Seconds s, Ctrl+C to stop)   " + (Get-Date -Format 'HH:mm:ss')) -ForegroundColor Cyan
        Write-Host ""
        foreach ($line in $output) {
            $text = "$line"
            if ($text -match '^\| (\d\. .*?)\s*\|$') {
                Write-Host ""
                Write-Host $Matches[1] -ForegroundColor Yellow
            } elseif ($text -match '^\+-+\+$' -or $text -match '^\| table') {
                # skip the frame of the one-cell title result
            } else {
                Write-Host $text
            }
        }
        Start-Sleep -Seconds $Seconds
    }
} finally {
    Remove-Item $optionFile -Force -ErrorAction SilentlyContinue
}
