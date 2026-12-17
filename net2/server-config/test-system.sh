#!/usr/bin/env bash
# NET2 guide, section 17: checks every part of the system, one by one.
# Usage on the server:   bash test-system.sh https://api.YOUR-DOMAIN.com
# (Leave out the URL to skip the public test.)
PUBLIC_URL="${1:-}"
pass=0; fail=0
check() {  # check "name" command...
    local name="$1"; shift
    if "$@" >/dev/null 2>&1; then echo "PASS  $name"; pass=$((pass+1))
    else echo "FAIL  $name"; fail=$((fail+1)); fi
}

check "ScyllaDB container running"  sh -c "sudo docker ps --format '{{.Names}}' | grep -qx scylla"
check "ScyllaDB answers CQL"        sudo docker exec scylla cqlsh -e "DESCRIBE KEYSPACE mobile_app_db"
check "Node API service is running" systemctl is-active --quiet mobile-api
check "Nginx is running"            systemctl is-active --quiet nginx
check "Cloudflare tunnel running"   systemctl is-active --quiet cloudflared
check "API answers on :3000"        curl -fsS http://127.0.0.1:3000/
check "Nginx proxy answers on :8080" curl -fsS http://127.0.0.1:8080/
check "Firewall is active"          sh -c "sudo ufw status | grep -q 'Status: active'"
check "ScyllaDB only on localhost"  sh -c "ss -ltn | grep ':9042 ' | grep -q '127.0.0.1'"

if [ -n "$PUBLIC_URL" ]; then
    check "Public URL answers"      curl -fsS "$PUBLIC_URL/"
    EMAIL="test$(date +%s)@example.com"
    check "Register a user"         curl -fsS -X POST "$PUBLIC_URL/api/register" \
        -H "Content-Type: application/json" \
        -d "{\"fullname\":\"Test User\",\"email\":\"$EMAIL\",\"password\":\"Password123!\"}"
    TOKEN=$(curl -fsS -X POST "$PUBLIC_URL/api/login" -H "Content-Type: application/json" \
        -d "{\"email\":\"$EMAIL\",\"password\":\"Password123!\"}" | sed -n 's/.*"token":"\([^"]*\)".*/\1/p')
    check "Log in returns a token"  test -n "$TOKEN"
    check "Profile with token"      curl -fsS "$PUBLIC_URL/api/profile" -H "Authorization: Bearer $TOKEN"
fi

echo; echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
