#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
port=$(python -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
trap 'pg_ctl -D "$tmp/db" -m fast stop >/dev/null || true; rm -rf "$tmp"' EXIT
export PGPASSWORD=$(python -c "import secrets;print(secrets.token_hex(24))")
printenv PGPASSWORD > "$tmp/password"
initdb -U postgres -D "$tmp/db" --encoding=UTF8 --locale=C -A scram-sha-256 --pwfile="$tmp/password" >/dev/null
pg_ctl -w -D "$tmp/db" -l "$tmp/log" -o "-h 127.0.0.1 -p $port -c unix_socket_directories=''" start || { cat "$tmp/log";exit 1; }
python integration/trial-test.py "$port"
