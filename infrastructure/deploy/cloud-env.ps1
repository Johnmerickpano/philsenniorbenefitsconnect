# Shared helper: reads ScyllaDB Cloud settings into this PowerShell session
# (nothing is printed). Uses .env.cloud in the project root (never committed),
# so the normal .env keeps the local Docker values. Dot-source it:
#   . "$PSScriptRoot\cloud-env.ps1"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$envFile = Join-Path $root ".env.cloud"
if (-not (Test-Path $envFile)) { throw "No .env.cloud in $root. Create it with the ScyllaDB Cloud values (see infrastructure/deploy/RAILWAY-SCYLLA-CLOUD.md)." }

$cloud = @{}
foreach ($line in Get-Content $envFile) {
  if ($line -match '^\s*([A-Z0-9_]+)\s*=(.*)$') { $cloud[$Matches[1]] = $Matches[2].Trim() }
}
foreach ($k in 'SCYLLA_HOSTS', 'SCYLLA_USER', 'SCYLLA_PASS') {
  if (-not $cloud[$k] -or $cloud[$k] -in @('127.0.0.1', 'localhost')) {
    throw "$k in .env.cloud must hold the ScyllaDB Cloud value (cluster Connect tab)."
  }
}
$cloudHost = ($cloud['SCYLLA_HOSTS'] -split ',')[0].Trim()
$cloudPort = if ($cloud['SCYLLA_PORT']) { $cloud['SCYLLA_PORT'] } else { '9042' }
$cloudSsl = if ($cloud['SCYLLA_TLS'] -eq 'true') { 'true' } else { 'false' }
$cloudKeyspace = if ($cloud['SCYLLA_KEYSPACE']) { $cloud['SCYLLA_KEYSPACE'] } else { 'psbc' }
