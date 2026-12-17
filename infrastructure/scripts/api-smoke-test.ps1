# End-to-end API test (77 checks) against an ISOLATED keyspace (psbc_test).
# Starts a throwaway backend container on port 8081, wipes psbc_test, creates a
# test admin, runs the checks, then removes the container. Your real data is untouched.
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\scripts\api-smoke-test.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
$testPassword = "SmokeTest-Admin-" + (Get-Random -Maximum 99999)
$network = "philsenniorbenefitsconnect_psbc-net"

docker compose --profile backend build backend | Out-Null
& "$PSScriptRoot\migrate.ps1" -Keyspace psbc_test | Out-Null
& "$PSScriptRoot\wipe-data.ps1" -Keyspace psbc_test -Force | Out-Null
docker rm -f psbc-backend-test 2>$null | Out-Null
docker run --rm --network $network --env-file .env -e SCYLLA_HOSTS=scylla -e SCYLLA_KEYSPACE=psbc_test `
  -e PSBC_ADMIN_STAFF_ID=OSCA-0001 -e PSBC_ADMIN_FULL_NAME="Test Administrator" -e PSBC_ADMIN_PASSWORD=$testPassword `
  --entrypoint /usr/local/bin/createadmin philsenniorbenefitsconnect-backend | Out-Null
docker run -d --name psbc-backend-test --network $network --env-file .env -e SCYLLA_HOSTS=scylla `
  -e SCYLLA_KEYSPACE=psbc_test -e LOOKUP_MAX_PER_OSCA_ID=5 -p 8081:8080 philsenniorbenefitsconnect-backend | Out-Null
for ($i = 0; $i -lt 30; $i++) {
  try { if ((Invoke-WebRequest -UseBasicParsing http://localhost:8081/health/ready).StatusCode -eq 200) { break } } catch { Start-Sleep -Seconds 1 }
}
try {
  node "$PSScriptRoot\smoke\api-smoke.mjs" http://localhost:8081 $testPassword
  $code = $LASTEXITCODE
} finally {
  docker rm -f psbc-backend-test | Out-Null
}
exit $code
