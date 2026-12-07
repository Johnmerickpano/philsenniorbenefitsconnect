# Shared helper: reads ScyllaDB Cloud settings from the project .env into this
# PowerShell session's environment (nothing is printed). Dot-source it:
#   . "$PSScriptRoot\cloud-env.ps1"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$envFile = Join-Path $root ".env"
if (-not (Test-Path $envFile)) { throw "No .env in $root. Copy .env.example to .env and fill in the ScyllaDB Cloud values." }

$cloud = @{}
foreach ($line in Get-Content $envFile) {
  if ($line -match '^\s*([A-Z0-9_]+)\s*=(.*)$') { $cloud[$Matches[1]] = $Matches[2].Trim() }
}
foreach ($k in 'SCYLLA_HOSTS', 'SCYLLA_USER', 'SCYLLA_PASS') {
  if (-not $cloud[$k] -or $cloud[$k] -in @('127.0.0.1', 'localhost')) {
    throw "$k in .env must hold the ScyllaDB Cloud value (cluster Connect tab)."
  }
}
$cloudHost = ($cloud['SCYLLA_HOSTS'] -split ',')[0].Trim()
$cloudPort = if ($cloud['SCYLLA_PORT']) { $cloud['SCYLLA_PORT'] } else { '9042' }
$cloudSsl = if ($cloud['SCYLLA_TLS'] -eq 'true') { 'true' } else { 'false' }
$cloudKeyspace = if ($cloud['SCYLLA_KEYSPACE']) { $cloud['SCYLLA_KEYSPACE'] } else { 'psbc' }
