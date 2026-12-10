#!/bin/bash
# One-time setup on a fresh Ubuntu server (Oracle Cloud Always Free, ARM or x86).
# Run from this folder after uploading the project:
#   cd ~/psbc/infrastructure/deploy && bash setup-server.sh
# Running it again is safe: it keeps the existing .env and only restarts the services.
set -euo pipefail
cd "$(dirname "$0")"

echo "== 1/4 Docker"
if ! command -v docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER" || true
fi

echo "== 2/4 Firewall: allow web traffic (80, 443)"
# Oracle's Ubuntu images block everything except SSH in iptables, in addition to the
# cloud "Security List" (open 80 and 443 there too, see README.md).
for port in 80 443; do
  sudo iptables -C INPUT -p tcp --dport "$port" -m state --state NEW -j ACCEPT 2>/dev/null \
    || sudo iptables -I INPUT 1 -p tcp --dport "$port" -m state --state NEW -j ACCEPT
done
sudo iptables -C INPUT -p udp --dport 443 -j ACCEPT 2>/dev/null || sudo iptables -I INPUT 1 -p udp --dport 443 -j ACCEPT
if command -v netfilter-persistent >/dev/null 2>&1; then
  sudo netfilter-persistent save
else
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y iptables-persistent >/dev/null && sudo netfilter-persistent save
fi

echo "== 3/4 Settings (.env)"
if [ ! -f .env ]; then
  ip=$(curl -fsS https://api.ipify.org)
  domain="$(echo "$ip" | tr '.' '-').sslip.io"
  cp server.env.example .env
  sed -i "s|^PSBC_DOMAIN=.*|PSBC_DOMAIN=${domain}|" .env
  sed -i "s|^JWT_ACCESS_SECRET=.*|JWT_ACCESS_SECRET=$(openssl rand -base64 48 | tr -d '\n/+=')|" .env
  sed -i "s|^JWT_REFRESH_SECRET=.*|JWT_REFRESH_SECRET=$(openssl rand -base64 48 | tr -d '\n/+=')|" .env
  sed -i "s|^CORS_ALLOWED_ORIGINS=.*|CORS_ALLOWED_ORIGINS=https://${domain}|" .env
  chmod 600 .env
  echo "Created .env for https://${domain}"
else
  echo "Keeping existing .env"
fi
mkdir -p dashboard
domain=$(grep '^PSBC_DOMAIN=' .env | cut -d= -f2)

echo "== 4/4 Start (first start takes a few minutes: build + database warm-up)"
sudo docker compose up -d --build

echo "Waiting for https://${domain}/health ..."
for i in $(seq 1 60); do
  if curl -fsS "https://${domain}/health" >/dev/null 2>&1; then
    echo
    echo "READY:  https://${domain}"
    echo "Use this as API_BASE_URL in frontend/apps/mobile/config/cloud.json"
    exit 0
  fi
  sleep 5
done
echo "Not answering yet. Check:  sudo docker compose ps   and   sudo docker compose logs --tail 50"
exit 1
