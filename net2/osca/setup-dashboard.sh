#!/bin/bash
# Puts the OSCA staff web dashboard on this server, at
#   https://YOUR-TUNNEL.trycloudflare.com/dashboard/
# and creates the first OSCA Head (admin) account if there is none yet.
#
# Before running it, build the dashboard on your PC and copy it here
# (see net2/README.md, Part L). Then:
#   cd ~/philsenniorbenefitsconnect
#   sudo bash net2/osca/setup-dashboard.sh ~/dashboard-web
#
# Needs setup-osca-backend.sh to have run first.
set -euo pipefail

SRC="${1:-}"
DEST=/var/www/psbc-dashboard
ENV_FILE=/etc/psbc/backend.env

if [ "$(id -u)" -ne 0 ]; then
    echo "Please run with sudo:  sudo bash net2/osca/setup-dashboard.sh ~/dashboard-web"; exit 1
fi
if [ -z "$SRC" ] || [ ! -f "$SRC/index.html" ]; then
    echo "Give the folder you copied from your PC, for example:"
    echo "  sudo bash net2/osca/setup-dashboard.sh /home/$SUDO_USER/dashboard-web"
    exit 1
fi
if ! grep -q 'href="/dashboard/"' "$SRC/index.html"; then
    echo "This build was not made with --base-href /dashboard/ . Build it again (README Part L)."; exit 1
fi
if [ ! -f "$ENV_FILE" ] || ! docker ps --format '{{.Names}}' | grep -qx psbc-backend; then
    echo "The OSCA backend is not running. Run first:  sudo bash net2/osca/setup-osca-backend.sh"; exit 1
fi

echo "== 1/2 Copying the dashboard to $DEST"
rm -rf "$DEST"
mkdir -p "$DEST"
cp -r "$SRC"/. "$DEST"/
chmod -R a+rX "$DEST"
echo "Done."

echo
echo "== 2/2 First OSCA Head account"
read -r -p "Staff ID [OSCA-0001]: " STAFF_ID
STAFF_ID="${STAFF_ID:-OSCA-0001}"
read -r -p "Full name: " FULL_NAME
while true; do
    read -r -s -p "Password (10+ characters, must not contain the staff ID): " PASSWORD; echo
    read -r -s -p "Type it again: " PASSWORD2; echo
    [ "$PASSWORD" = "$PASSWORD2" ] && break
    echo "They did not match, try again."
done
if docker run --rm --network host --env-file "$ENV_FILE" \
    -e PSBC_ADMIN_STAFF_ID="$STAFF_ID" -e PSBC_ADMIN_FULL_NAME="$FULL_NAME" \
    -e PSBC_ADMIN_PASSWORD="$PASSWORD" \
    --entrypoint /usr/local/bin/createadmin psbc-backend 2>&1 | grep -v 'PSBC_ADMIN_PASSWORD from .env'; then
    echo "You will be asked to choose a new password at your first sign-in."
else
    echo "(No account was made. If it says one already exists, just sign in with it.)"
fi

echo
echo "Done. Now update Nginx (README Part L) and open https://YOUR-TUNNEL.trycloudflare.com/dashboard/"
