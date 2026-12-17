# Uploads the backend and server files to the cloud server (no .env, no backups, no data).
# Run from the project root on this PC:
#   powershell -ExecutionPolicy Bypass -File .\infrastructure\deploy\upload.ps1 -Server ubuntu@<SERVER-IP> -Key C:\path\to\ssh-key.key
# Then on the server:  cd ~/psbc/infrastructure/deploy && bash setup-server.sh
# For later updates run this again, then on the server:  cd ~/psbc/infrastructure/deploy && sudo docker compose up -d --build
param(
  [Parameter(Mandatory = $true)][string]$Server,
  [Parameter(Mandatory = $true)][string]$Key
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$archive = Join-Path $env:TEMP "psbc-upload.tar.gz"

Push-Location $root
try {
  # Only what the server needs. The server's own .env lives in infrastructure/deploy and is never overwritten.
  tar -czf $archive --exclude="backend/bin" --exclude="backend/tmp" --exclude="*.exe" --exclude="*.log" --exclude="infrastructure/deploy/.env" --exclude="infrastructure/deploy/dashboard" backend infrastructure/deploy infrastructure/scripts/init-keyspace.sh
  if ($LASTEXITCODE -ne 0) { throw "tar failed" }
} finally { Pop-Location }

scp -i $Key -o StrictHostKeyChecking=accept-new $archive "${Server}:psbc-upload.tar.gz"
if ($LASTEXITCODE -ne 0) { throw "scp failed" }
# Scripts must have Unix line endings on the server.
ssh -i $Key $Server "mkdir -p ~/psbc && tar -xzf ~/psbc-upload.tar.gz -C ~/psbc && rm ~/psbc-upload.tar.gz && sed -i 's/\r$//' ~/psbc/infrastructure/deploy/*.sh"
if ($LASTEXITCODE -ne 0) { throw "extract on server failed" }
Remove-Item $archive
Write-Host "Uploaded to ${Server}:~/psbc"
