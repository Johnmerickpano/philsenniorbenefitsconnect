# Runs all Go unit + integration tests inside Docker on the Scylla network,
# against the isolated psbc_test keyspace (created/migrated if needed).
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\test-backend.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
& "$PSScriptRoot\migrate.ps1" -Keyspace psbc_test | Out-Null
docker run --rm --network philsenniorbenefitsconnect_psbc-net `
  -v "${root}\backend:/src" -v psbc-gomod:/go/pkg/mod -w /src `
  -e SCYLLA_HOSTS=scylla -e PSBC_INTEGRATION_TEST=1 -e PSBC_TEST_KEYSPACE=psbc_test `
  golang:1.27.3-alpine go test -count=1 ./...
exit $LASTEXITCODE
