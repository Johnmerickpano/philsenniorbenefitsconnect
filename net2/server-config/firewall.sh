#!/usr/bin/env bash
# NET2 guide, section 16 step 1: UFW firewall.
# Run on the server:   sudo bash firewall.sh
set -euo pipefail

ufw default deny incoming
ufw default allow outgoing

# SSH, so you can still log in remotely
ufw allow OpenSSH

# Samba ONLY from your home/school LAN (change the range to match `hostname -I`).
# Never open 139/445 to the whole internet.
ufw allow from 192.168.1.0/24 to any app Samba || echo "Samba not installed yet, skipping its rule"

# No need to open 3000, 3306 or 8080:
# Cloudflare Tunnel connects OUT to Cloudflare, so nothing comes IN on those ports.

ufw --force enable
ufw status verbose
