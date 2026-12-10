# Deletes ALL data rows in the keyspace but keeps the schema, the migration history
# and reference data (barangay list). Take a backup first (see README "Backup").
#
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\wipe-data.ps1 -Force
param(
  [string]$Container = "psbc-scylla",
  [string]$Keyspace = "psbc",
  [switch]$Force
)
$ErrorActionPreference = "Stop"

# Tables that are never wiped.
$keep = @("schema_migrations", "barangays_by_city")

if (-not $Force) {
  Write-Host "This permanently deletes every data row in keyspace '$Keyspace' (except: $($keep -join ', '))."
  Write-Host "Re-run with -Force to proceed."
  exit 1
}

$raw = docker exec $Container cqlsh -e "SELECT table_name FROM system_schema.tables WHERE keyspace_name = '$Keyspace';" 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { throw "Could not list tables: $raw" }

$tables = $raw -split "`r?`n" |
  ForEach-Object { $_.Trim() } |
  Where-Object { $_ -match '^[a-z0-9_]+$' -and $_ -ne 'table_name' }

foreach ($table in $tables) {
  if ($keep -contains $table) {
    Write-Host "keep      $table"
    continue
  }
  $out = docker exec $Container cqlsh -e "TRUNCATE $Keyspace.$table;" 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) { throw "TRUNCATE $table failed: $out" }
  Write-Host "truncated $table"
}
Write-Host "Wipe finished."
