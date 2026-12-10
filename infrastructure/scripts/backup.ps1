# Backs up the PhilSenior database (local Docker ScyllaDB) to a timestamped folder:
#   <Destination>\<yyyy-MM-dd-HHmmss>\schema.cql       keyspace + table definitions
#   <Destination>\<yyyy-MM-dd-HHmmss>\csv\<table>.csv  one file per table (with header)
#   <Destination>\<yyyy-MM-dd-HHmmss>\manifest.json    tables, row counts, time
#
# Run from the project root:
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\backup.ps1
# Options: -Keyspace psbc  -Destination C:\Users\<you>\PSBC-backups  -Keep 14
#
# Backups hold personal data: keep the destination OUTSIDE the project, OneDrive and Git.
# Login sessions, lookup lockout counters and idempotency keys are not backed up
# (short-lived; restoring old sessions would undo sign-outs). After a restore,
# staff simply sign in again.
param(
  [string]$Container = "psbc-scylla",
  [string]$Keyspace = "psbc",
  [string]$Destination = (Join-Path $env:USERPROFILE "PSBC-backups"),
  [int]$Keep = 14
)
$ErrorActionPreference = "Stop"
if ($Keyspace -notmatch '^[a-z][a-z0-9_]*$') { throw "Invalid keyspace name: $Keyspace" }

# Tables that are never backed up (see header).
$Skip = @('refresh_tokens_by_hash', 'refresh_tokens_by_user', 'rate_limit_events', 'idempotency_keys')

function Invoke-Cql([string]$cql) {
  $out = docker exec $Container cqlsh -e $cql 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) { throw "cqlsh failed: $out" }
  return $out
}

# Table list straight from the schema, so new tables are included automatically.
$listing = Invoke-Cql "SELECT table_name FROM system_schema.tables WHERE keyspace_name = '$Keyspace';"
$tables = @($listing -split "`r?`n" | ForEach-Object { $_.Trim() } |
  Where-Object { $_ -match '^[a-z][a-z0-9_]*$' -and $_ -ne 'table_name' } | Sort-Object)
if ($tables.Count -eq 0) { throw "Keyspace '$Keyspace' has no tables (is the database running?)" }
$tables = @($tables | Where-Object { $Skip -notcontains $_ })

$stamp = Get-Date -Format "yyyy-MM-dd-HHmmss"
$target = Join-Path $Destination $stamp
$csvDir = Join-Path $target "csv"
New-Item -ItemType Directory -Force -Path $csvDir | Out-Null
$inside = "/tmp/psbc-backup-$stamp"

Write-Host "Backing up keyspace '$Keyspace' ($($tables.Count) tables) to $target"
try {
  docker exec $Container mkdir -p "$inside" | Out-Null

  # Schema (CREATE KEYSPACE + CREATE TABLE statements).
  $schema = Invoke-Cql "DESCRIBE KEYSPACE $Keyspace;"
  [System.IO.File]::WriteAllText((Join-Path $target "schema.cql"), $schema.Trim() + "`n")

  # One cqlsh run exports every table.
  $copy = ($tables | ForEach-Object { "COPY $Keyspace.$_ TO '$inside/$_.csv' WITH HEADER = true;" }) -join "`n"
  $script = Join-Path $env:TEMP "psbc-backup-$stamp.cql"
  [System.IO.File]::WriteAllText($script, $copy)
  docker cp $script "${Container}:$inside/backup.cql" | Out-Null
  Remove-Item $script
  $out = docker exec $Container cqlsh -f "$inside/backup.cql" 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) { throw "Export failed: $out" }

  docker cp "${Container}:$inside/." $csvDir | Out-Null
  Remove-Item (Join-Path $csvDir "backup.cql") -ErrorAction SilentlyContinue

  # Manifest: rows per table (data lines in each CSV).
  $counts = [ordered]@{}
  foreach ($t in $tables) {
    $file = Join-Path $csvDir "$t.csv"
    if (-not (Test-Path $file)) { throw "Export of table $t is missing" }
    # cqlsh writes a header line, then one line per row (quoted values may span lines,
    # so the count is approximate for multi-line text; restore uses the CSV itself).
    $counts[$t] = [Math]::Max(0, @(Get-Content $file).Count - 1)
  }
  $manifest = [ordered]@{
    keyspace = $Keyspace; created_at = (Get-Date).ToString("o"); tables = $counts
    skipped = $Skip; note = "Holds personal data. Keep outside the project, OneDrive and Git."
  }
  ($manifest | ConvertTo-Json -Depth 4) | Set-Content -Encoding utf8 (Join-Path $target "manifest.json")
}
catch {
  Remove-Item -Recurse -Force $target -ErrorAction SilentlyContinue
  throw
}
finally {
  docker exec $Container rm -rf "$inside" 2>$null | Out-Null
}

# Keep only the newest $Keep backups (folders named by timestamp).
$old = @(Get-ChildItem $Destination -Directory | Where-Object { $_.Name -match '^\d{4}-\d{2}-\d{2}-\d{6}$' } |
  Sort-Object Name -Descending | Select-Object -Skip $Keep)
foreach ($dir in $old) { Remove-Item -Recurse -Force $dir.FullName; Write-Host "removed old backup $($dir.Name)" }

$rows = ($counts.Values | Measure-Object -Sum).Sum
Write-Host "Backup finished: $target ($($tables.Count) tables, about $rows rows)."
