# Creates the first OSCA Head account on ScyllaDB Cloud. Asks for the details;
# nothing is saved. The account must choose a new password at first sign-in.
# Run from the project root (after cloud-migrate.ps1):
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\deploy\cloud-create-admin.ps1
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\cloud-env.ps1"

$staffId = Read-Host "Staff ID (e.g. OSCA-0001)"
$fullName = Read-Host "Full name"
$email = Read-Host "Official email"
$secure = Read-Host "Temporary password" -AsSecureString
$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))

docker build -q -t psbc-backend-tools "${root}\backend" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Backend image build failed." }

# Passed to Docker by name only, so secrets never appear on a command line.
$env:SCYLLA_HOSTS = $cloud['SCYLLA_HOSTS']
$env:SCYLLA_PORT = $cloudPort
$env:SCYLLA_DC = $cloud['SCYLLA_DC']
$env:SCYLLA_USER = $cloud['SCYLLA_USER']
$env:SCYLLA_PASS = $cloud['SCYLLA_PASS']
$env:SCYLLA_TLS = $cloudSsl
$env:SCYLLA_KEYSPACE = $cloudKeyspace
$env:PSBC_ADMIN_STAFF_ID = $staffId
$env:PSBC_ADMIN_FULL_NAME = $fullName
$env:PSBC_ADMIN_EMAIL = $email
$env:PSBC_ADMIN_PASSWORD = $plain
try {
  docker run --rm -e SCYLLA_HOSTS -e SCYLLA_PORT -e SCYLLA_DC -e SCYLLA_USER -e SCYLLA_PASS -e SCYLLA_TLS -e SCYLLA_KEYSPACE `
    -e PSBC_ADMIN_STAFF_ID -e PSBC_ADMIN_FULL_NAME -e PSBC_ADMIN_EMAIL -e PSBC_ADMIN_PASSWORD `
    --entrypoint createadmin psbc-backend-tools
  if ($LASTEXITCODE -ne 0) { throw "createadmin failed (exit $LASTEXITCODE)." }
} finally {
  Remove-Item Env:PSBC_ADMIN_PASSWORD, Env:SCYLLA_PASS -ErrorAction SilentlyContinue
  $plain = $null
}
