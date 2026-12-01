# Applies backend/migrations/*.cql in order and records each in <keyspace>.schema_migrations.
# Run from the project root:
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\migrate.ps1
# Integration-test keyspace (created if missing):
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\migrate.ps1 -Keyspace psbc_test
param(
  [string]$Container = "psbc-scylla",
  [string]$Keyspace = "psbc"
)
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$dir = Join-Path $root "backend\migrations"

if ($Keyspace -notmatch '^[a-z][a-z0-9_]*$') { throw "Invalid keyspace name: $Keyspace" }

function Invoke-Cql([string]$cql) {
  $out = docker exec $Container cqlsh -e $cql 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) { throw "cqlsh failed: $out" }
  return $out
}

# Same options as init-keyspace.sh (tablets disabled: required for LWT).
Invoke-Cql "CREATE KEYSPACE IF NOT EXISTS $Keyspace WITH replication = {'class': 'NetworkTopologyStrategy', 'replication_factor': 1} AND durable_writes = true AND TABLETS = {'enabled': false};" | Out-Null
Invoke-Cql "CREATE TABLE IF NOT EXISTS $Keyspace.schema_migrations (version text PRIMARY KEY, description text, applied_at timestamp);" | Out-Null

Get-ChildItem $dir -Filter *.cql | Sort-Object Name | ForEach-Object {
  $file = $_
  $version = $file.BaseName.Split("_")[0]
  $check = Invoke-Cql "SELECT version FROM $Keyspace.schema_migrations WHERE version = '$version';"
  if ($check -match "\(1 rows\)") {
    Write-Host "skip   $($file.Name) (already applied)"
    return
  }
  Write-Host "apply  $($file.Name)"
  # Migration files reference the 'psbc' keyspace; retarget them when another keyspace is requested.
  $tmp = Join-Path $env:TEMP "psbc-migrate-$($file.Name)"
  $content = Get-Content -Raw $file.FullName
  if ($Keyspace -ne "psbc") { $content = $content -replace '\bpsbc\.', "$Keyspace." }
  [System.IO.File]::WriteAllText($tmp, $content)
  docker cp $tmp "${Container}:/tmp/$($file.Name)" | Out-Null
  Remove-Item $tmp
  $out = docker exec $Container cqlsh -f "/tmp/$($file.Name)" 2>&1 | Out-String
  if ($LASTEXITCODE -ne 0) { Write-Host $out; throw "Migration $($file.Name) failed" }
  Invoke-Cql "INSERT INTO $Keyspace.schema_migrations (version, description, applied_at) VALUES ('$version', '$($file.BaseName)', toTimestamp(now()));" | Out-Null
}
Write-Host "Migrations finished."
