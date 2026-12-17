#!/usr/bin/env bash
# Starts ScyllaDB in Docker and loads schema.cql. Safe to run again.
# Usage on the VM:   sudo bash setup-scylla.sh
set -euo pipefail
cd "$(dirname "$0")"

IMAGE=scylladb/scylla:2026.4

# ScyllaDB needs more "async I/O" slots than Ubuntu gives by default.
echo "fs.aio-max-nr = 1048576" > /etc/sysctl.d/99-scylla.conf
sysctl -q -p /etc/sysctl.d/99-scylla.conf

if docker ps -a --format '{{.Names}}' | grep -qx scylla; then
    echo "Container 'scylla' already exists, starting it."
    docker start scylla >/dev/null
else
    echo "Creating container 'scylla' (the first download takes a few minutes)."
    # -p 127.0.0.1:9042:9042   only programs inside this VM can reach port 9042
    # -v scylla-data:...       the data survives if the container is removed
    # --restart always         start again when Ubuntu boots
    # --smp 1 --memory 1G      use 1 CPU core and 1 GB of RAM
    # --overprovisioned 1      play nice with other programs on the same VM
    # --developer-mode 1       skip disk speed checks that fail inside VirtualBox
    docker run -d --name scylla --restart always \
        -p 127.0.0.1:9042:9042 \
        -v scylla-data:/var/lib/scylla \
        "$IMAGE" \
        --smp 1 --memory 1G --overprovisioned 1 --developer-mode 1 >/dev/null
fi

echo -n "Waiting for ScyllaDB to be ready (about 1 minute)"
for i in $(seq 1 60); do
    if docker exec scylla cqlsh -e "SELECT now() FROM system.local" >/dev/null 2>&1; then
        echo " ready."
        break
    fi
    if [ "$i" -eq 60 ]; then
        echo; echo "ScyllaDB did not start. See why with:  sudo docker logs scylla"
        exit 1
    fi
    echo -n "."; sleep 5
done

docker exec -i scylla cqlsh < schema.cql
echo "Tables in mobile_app_db:"
docker exec scylla cqlsh -e "DESCRIBE TABLES" -k mobile_app_db
