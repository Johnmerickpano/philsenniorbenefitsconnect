# Restores a backup made by backup.ps1 into the local Docker ScyllaDB.
#
# Run from the project root:
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\restore.ps1 -BackupPath C:\Users\<you>\PSBC-backups\2026-12-01-195919
#
# What it does:
#   1. Checks the backup folder (schema.cql, csv\, manifest.json).
#   2. If the target keyspace exists: asks for confirmation (skip with -Force) and
#      takes a safety backup first (skip with -NoSafetyBackup), so a restore can be undone.
#      If it does not exist: creates it from the backup's schema.cql.
#   3. Empties every table in the backup and loads its CSV, then signs everyone out
#      (old login sessions are not restored; staff sign in again).
#   4. Compares the restored row counts with the backup's manifest.
#
# Restore into a separate keyspace to check a backup without touching live data:
#   ... restore.ps1 -BackupPath <folder> -Keyspace psbc_restore_check -Force
param(
  [Parameter(Mandatory = $true)][string]$BackupPath,
  [string]$Keyspace = "psbc",
  [string]$Container = "psbc-scylla",
  [switch]$Force,
  [switch]$NoSafetyBackup
)
$ErrorActionPreference = "Stop"
if ($Keyspace -notmatch '^[a-z][a-z0-9_]*$') { throw "Invalid keyspace name: $Keyspace" }

$schemaFile = Join-Path $BackupPath "schema.cql"
$csvDir = Join-Path $BackupPath "csv"
$manifestFile = Join-Path $BackupPath "manifest.json"
foreach ($p in @($schemaFile, $csvDir, $manifestFile)) {
  if (-not (Test-Path $p)) { throw "Not a backup folder (missing $(Split-Path -Leaf $p)): $BackupPath" }
}
$manifest = Get-Content -Raw $manifestFile | ConvertFrom-Json
$source = $manifest.keyspace
$tables = @($manifest.tables.PSObject.Properties.Name | Sort-Object)
foreach ($t in $tables) {
  if ($t -notmatch '^[a-z][a-z0-9_]*$') { throw "Invalid table name in manifest: $t" }
  if (-not (Test-Path (Join-Path $csvDir "$t.csv"))) { throw "Backup is missing csv\$t.csv" }
}

function Invoke-Cql([string]$cql) {
  $out = docker exec $Container cqlsh -e $cql 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) { throw "cqlsh failed: $out" }
  return $out
}
function Invoke-CqlFile([string]$text, [string]$name) {
  $local = Join-Path $env:TEMP $name
  [System.IO.File]::WriteAllText($local, $text)
  docker cp $local "${Container}:/tmp/$name" | Out-Null
  Remove-Item $local
  $out = docker exec $Container cqlsh -f "/tmp/$name" 2>&1 | Out-String
  $code = $LASTEXITCODE
  docker exec $Container rm -f "/tmp/$name" | Out-Null
  if ($code -ne 0) { throw "cqlsh failed: $out" }
  return $out
}

$existing = Invoke-Cql "SELECT keyspace_name FROM system_schema.keyspaces WHERE keyspace_name = '$Keyspace';"
$exists = $existing -match "\b$Keyspace\b" -and $existing -notmatch '\(0 rows\)'

Write-Host "Backup:  $BackupPath  (keyspace '$source', $($tables.Count) tables, made $($manifest.created_at))"
Write-Host "Target:  keyspace '$Keyspace' $(if ($exists) { '(exists: ALL its data will be replaced)' } else { '(new: will be created)' })"

if ($exists) {
  if (-not $Force) {
    $answer = Read-Host "Type RESTORE to replace all data in '$Keyspace'"
    if ($answer -ne "RESTORE") { Write-Host "Cancelled. Nothing was changed."; exit 1 }
  }
  if (-not $NoSafetyBackup) {
    Write-Host "Safety backup of the current data first..."
    & (Join-Path $PSScriptRoot "backup.ps1") -Keyspace $Keyspace -Container $Container
    if (-not $?) { throw "Safety backup failed; restore stopped. Nothing was changed." }
  }
} else {
  # Create the keyspace and tables from the backup's schema (retargeted when restoring elsewhere).
  $schema = Get-Content -Raw $schemaFile
  if ($Keyspace -ne $source) {
    $schema = $schema -replace "\bKEYSPACE $source\b", "KEYSPACE $Keyspace" -replace "\b$source\.", "$Keyspace."
  }
  Invoke-CqlFile $schema "psbc-restore-schema.cql" | Out-Null
  Write-Host "Created keyspace '$Keyspace' from the backup schema."
}

# Copy the CSV files into the container, then empty and reload every table in one cqlsh run.
$inside = "/tmp/psbc-restore-" + (Get-Date -Format "yyyyMMddHHmmss")
docker exec $Container mkdir -p $inside | Out-Null
try {
  docker cp "$csvDir\." "${Container}:$inside" | Out-Null
  $statements = @(foreach ($t in $tables) {
      "TRUNCATE $Keyspace.$t;"
      "COPY $Keyspace.$t FROM '$inside/$t.csv' WITH HEADER = true;"
    })
  # Old sessions are never restored: everyone signs in again.
  $statements += @(foreach ($t in @($manifest.skipped)) {
      if ($t -match '^refresh_tokens_by_(hash|user)$') { "TRUNCATE $Keyspace.$t;" }
    })
  $out = Invoke-CqlFile (($statements | Where-Object { $_ }) -join "`n") "psbc-restore.cql"
  if ($out -match "Failed to import|Exceeded maximum number of insert errors") { throw "Some rows failed to load:`n$out" }
}
finally {
  docker exec $Container rm -rf $inside | Out-Null
}

# Verify: restored row counts against the backup manifest.
$problems = @()
foreach ($t in $tables) {
  $count = Invoke-Cql "SELECT COUNT(*) FROM $Keyspace.$t;"
  $n = [int]([regex]::Match($count, '(?m)^\s+(\d+)\s*$').Groups[1].Value)
  $expected = [int]$manifest.tables.$t
  if ($n -ne $expected) { $problems += "$t restored $n rows, backup lists $expected" }
}
if ($problems.Count -gt 0) {
  Write-Host "Restore finished with differences (counts in the manifest are line-based; a table with"
  Write-Host "multi-line text can differ). Check these tables:"
  $problems | ForEach-Object { Write-Host "  $_" }
  exit 2
}
Write-Host "Restore finished: $($tables.Count) tables into '$Keyspace'; row counts match the backup."
if ($Keyspace -eq "psbc") {
  Write-Host "Restart the backend so it reloads cached data:  docker compose --profile backend restart backend"
}
