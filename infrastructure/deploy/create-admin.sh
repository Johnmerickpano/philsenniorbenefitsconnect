#!/bin/bash
# Creates the first OSCA administrator on the server. Asks for the details; nothing
# is saved to disk. The account must choose a new password at first sign-in.
#   cd ~/psbc/infrastructure/deploy && bash create-admin.sh
set -euo pipefail
cd "$(dirname "$0")"
read -rp "Staff ID (e.g. OSCA-0001): " staff_id
read -rp "Full name: " full_name
read -rp "Official email: " email
read -rsp "Temporary password: " password; echo
sudo docker compose run --rm --no-deps \
  -e PSBC_ADMIN_STAFF_ID="$staff_id" \
  -e PSBC_ADMIN_FULL_NAME="$full_name" \
  -e PSBC_ADMIN_EMAIL="$email" \
  -e PSBC_ADMIN_PASSWORD="$password" \
  --entrypoint createadmin backend
