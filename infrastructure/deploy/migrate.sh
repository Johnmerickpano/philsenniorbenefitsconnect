#!/bin/bash
# Creates the keyspace and applies /migrations/*.cql in order, recording each in
# <keyspace>.schema_migrations. Safe to run again: applied files are skipped.
# Local/server Docker: defaults (host "scylla", no login).
# ScyllaDB Cloud: set CQL_HOST, CQL_PORT, CQL_USER, CQL_PASS (see cloud-migrate.ps1).
set -euo pipefail
KS="${SCYLLA_KEYSPACE:-psbc}"
RF="${SCYLLA_REPLICATION_FACTOR:-1}"
HOST="${CQL_HOST:-scylla}"
PORT="${CQL_PORT:-9042}"
[[ "$KS" =~ ^[a-z][a-z0-9_]*$ ]] || { echo "Invalid keyspace: $KS"; exit 1; }
[[ "$RF" =~ ^[0-9]+$ ]] || { echo "Invalid replication factor: $RF"; exit 1; }

args=("$HOST" "$PORT" --request-timeout=60 --connect-timeout=30)
if [ -n "${CQL_USER:-}" ]; then args+=(-u "$CQL_USER" -p "$CQL_PASS"); fi
if [ "${CQL_SSL:-false}" = "true" ]; then args+=(--ssl); export SSL_VALIDATE=false; fi
cq() { cqlsh "${args[@]}" "$@"; }

# Same options as infrastructure/scripts/init-keyspace.sh (tablets off: needed for LWT).
cq -e "CREATE KEYSPACE IF NOT EXISTS ${KS} WITH replication = {'class': 'NetworkTopologyStrategy', 'replication_factor': ${RF}} AND durable_writes = true AND TABLETS = {'enabled': false};"
cq -e "CREATE TABLE IF NOT EXISTS ${KS}.schema_migrations (version text PRIMARY KEY, description text, applied_at timestamp);"

for f in $(ls /migrations/*.cql | sort); do
  name=$(basename "$f" .cql)
  version=${name%%_*}
  if cq -e "SELECT version FROM ${KS}.schema_migrations WHERE version = '${version}';" | grep -q "(1 rows)"; then
    echo "skip   ${name}"
    continue
  fi
  echo "apply  ${name}"
  sed "s/\bpsbc\./${KS}./g" "$f" > /tmp/migration.cql
  cq -f /tmp/migration.cql
  cq -e "INSERT INTO ${KS}.schema_migrations (version, description, applied_at) VALUES ('${version}', '${name}', toTimestamp(now()));"
done
echo "Migrations finished."
