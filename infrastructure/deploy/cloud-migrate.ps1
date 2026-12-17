# Creates the keyspace and tables on ScyllaDB Cloud (backend/migrations, in order).
# Safe to run again: applied migrations are skipped. Needs Docker Desktop running and
# this PC's public IP in the cluster's Allowed IPs. Run from the project root:
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\deploy\cloud-migrate.ps1
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\cloud-env.ps1"

# Passed to Docker by name only, so the password never appears on a command line.
$env:CQL_HOST = $cloudHost
$env:CQL_PORT = $cloudPort
$env:CQL_USER = $cloud['SCYLLA_USER']
$env:CQL_PASS = $cloud['SCYLLA_PASS']
$env:CQL_SSL = $cloudSsl
$env:SCYLLA_KEYSPACE = $cloudKeyspace
# ScyllaDB Cloud clusters have 3 nodes: keep 3 copies of every row.
$env:SCYLLA_REPLICATION_FACTOR = "3"

$version = if ($cloud['SCYLLA_VERSION']) { $cloud['SCYLLA_VERSION'] } else { '6.2' }
docker run --rm `
  -v "${PSScriptRoot}\migrate.sh:/migrate.sh:ro" `
  -v "${root}\backend\migrations:/migrations:ro" `
  -e CQL_HOST -e CQL_PORT -e CQL_USER -e CQL_PASS -e CQL_SSL -e SCYLLA_KEYSPACE -e SCYLLA_REPLICATION_FACTOR `
  --entrypoint /bin/bash "scylladb/scylla:$version" /migrate.sh
$code = $LASTEXITCODE
Remove-Item Env:CQL_PASS
if ($code -ne 0) { throw "Migration failed (exit $code). Check the Allowed IPs and the .env values." }
