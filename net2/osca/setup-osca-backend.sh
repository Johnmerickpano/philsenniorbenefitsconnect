#!/bin/bash
# Runs the PhilSenior OSCA backend (Go, in backend/) on this Ubuntu server, so the
# senior app's "Check my record" lookup works through the Cloudflare Tunnel.
#
# It uses the ScyllaDB container 'scylla' you already made in Part B, with its own
# keyspace 'psbc' (your NET2 users in 'mobile_app_db' are not touched).
#
# Run from the project folder:
#   cd ~/philsenniorbenefitsconnect
#   sudo bash net2/osca/setup-osca-backend.sh
#
# Safe to run again (for example after a git pull): it rebuilds and restarts
# the backend and skips what is already done.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CONTAINER=scylla          # the ScyllaDB container from Part B
KEYSPACE=psbc
ENV_FILE=/etc/psbc/backend.env
PORT=8081                 # Nginx (8080) forwards /api/v1/ here

if [ "$(id -u)" -ne 0 ]; then
    echo "Please run with sudo:  sudo bash net2/osca/setup-osca-backend.sh"; exit 1
fi

step() { echo; echo "== $*"; }
cql() { docker exec "$CONTAINER" cqlsh -e "$1"; }

step "1/6 Checking ScyllaDB"
if ! docker exec "$CONTAINER" cqlsh -e "SELECT now() FROM system.local" >/dev/null 2>&1; then
    echo "ScyllaDB container '$CONTAINER' is not running. Start it with:  sudo docker start $CONTAINER"
    echo "then wait 1 minute and run this script again."; exit 1
fi
echo "ScyllaDB is running."

step "2/6 Creating the OSCA tables (keyspace '$KEYSPACE')"
cql "CREATE KEYSPACE IF NOT EXISTS $KEYSPACE WITH replication = {'class': 'NetworkTopologyStrategy', 'replication_factor': 1} AND durable_writes = true AND TABLETS = {'enabled': false};"
cql "CREATE TABLE IF NOT EXISTS $KEYSPACE.schema_migrations (version text PRIMARY KEY, description text, applied_at timestamp);"
for file in "$ROOT"/backend/migrations/*.cql; do
    name="$(basename "$file" .cql)"
    version="${name%%_*}"
    if cql "SELECT version FROM $KEYSPACE.schema_migrations WHERE version = '$version';" | grep -q "(1 rows)"; then
        echo "skip   $name"
        continue
    fi
    echo "apply  $name"
    docker cp "$file" "$CONTAINER:/tmp/$name.cql"
    docker exec "$CONTAINER" cqlsh -f "/tmp/$name.cql"
    cql "INSERT INTO $KEYSPACE.schema_migrations (version, description, applied_at) VALUES ('$version', '$name', toTimestamp(now()));"
done

step "3/6 Settings file $ENV_FILE"
if [ ! -f "$ENV_FILE" ]; then
    mkdir -p "$(dirname "$ENV_FILE")"
    cat > "$ENV_FILE" <<CONF
APP_ENV=production
HTTP_ADDR=127.0.0.1:$PORT
SCYLLA_HOSTS=127.0.0.1
SCYLLA_PORT=9042
SCYLLA_KEYSPACE=$KEYSPACE
SCYLLA_PIN_HOST=true
SCYLLA_TLS=false
JWT_ACCESS_SECRET=$(openssl rand -hex 32)
JWT_REFRESH_SECRET=$(openssl rand -hex 32)
LOOKUP_MAX_PER_OSCA_ID=5
LOGIN_STATS_PUBLIC=false
CONF
    chmod 600 "$ENV_FILE"
    echo "Created (with new random secrets)."
else
    echo "Already there, kept."
fi

step "4/6 Building the backend (the first time takes a few minutes)"
docker build -q -t psbc-backend "$ROOT/backend"

step "5/6 Starting the backend on 127.0.0.1:$PORT"
docker rm -f psbc-backend >/dev/null 2>&1 || true
# --network host: the backend reaches ScyllaDB on 127.0.0.1:9042 and listens on
# 127.0.0.1 only, so it is not reachable from outside this server.
docker run -d --name psbc-backend --restart always --network host \
    --env-file "$ENV_FILE" psbc-backend >/dev/null
echo -n "Waiting for it to be ready"
for i in $(seq 1 30); do
    if curl -fs "http://127.0.0.1:$PORT/health/ready" >/dev/null 2>&1; then echo " ready."; break; fi
    if [ "$i" -eq 30 ]; then
        echo; echo "The backend did not start. See why with:  sudo docker logs psbc-backend"; exit 1
    fi
    echo -n "."; sleep 2
done

step "6/6 Adding the demo senior records"
docker run --rm --network host --env-file "$ENV_FILE" --entrypoint /usr/local/bin/seeddemo psbc-backend

echo
echo "Done. Now update Nginx (see net2/README.md, Part K) if you have not yet."
