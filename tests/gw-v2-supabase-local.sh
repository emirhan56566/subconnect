#!/usr/bin/env bash
# Only a temporary local stack on a disposable GitHub runner. No cloud link,
# no account access token, no existing database and no production customer data.
set -euo pipefail
umask 077
root="$(pwd)"
tmp="$(mktemp -d)"
cd "$tmp"
unset SUPABASE_ACCESS_TOKEN SUPABASE_DB_PASSWORD
sb(){ npx --yes --package=supabase@2.122.1 supabase "$@"; }
cleanup(){ sb stop --no-backup >/dev/null 2>&1 || true; cd "$root"; rm -rf "$tmp"; }
trap cleanup EXIT
sb --version
sb init --help >/dev/null
sb init
# Isolate every Supabase port from other jobs on shared Docker hosts.
export GW_PORT_BASE="$(python -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]-1); s.close()')"
python - <<'PY'
import os,re,pathlib
p=pathlib.Path('supabase/config.toml'); s=p.read_text(); base=int(os.environ['GW_PORT_BASE']); s=re.sub(r'(?m)^(\s*(?:port|shadow_port|smtp_port|pop3_port)\s*=\s*)(5432[0-9])\b',lambda m:m[1]+str(base+int(m[2])-54320),s); p.write_text(s)
PY
export GW_EXPECT_API_PORT="$((GW_PORT_BASE+1))" GW_EXPECT_DB_PORT="$((GW_PORT_BASE+2))"
sb start --help >/dev/null
sb start >"$tmp/start.log" 2>&1 || { tail -50 "$tmp/start.log" | sed -E 's/eyJ[A-Za-z0-9._-]+/[redacted]/g; s/sb_(secret|publishable)_[A-Za-z0-9_-]+/[redacted]/g'; exit 1; }
sb status -o env >"$tmp/local.env"
set -a
source "$tmp/local.env"
set +a
# Only loopback local service URLs allowed.
case "$DB_URL" in postgresql://postgres:*@127.0.0.1:${GW_EXPECT_DB_PORT}/postgres|postgresql://postgres:*@localhost:${GW_EXPECT_DB_PORT}/postgres) ;; *) echo "Unexpected DB URL"; exit 1;; esac
case "$API_URL" in http://127.0.0.1:${GW_EXPECT_API_PORT}|http://localhost:${GW_EXPECT_API_PORT}) ;; *) echo "Unexpected API URL"; exit 1;; esac
psql "$DB_URL" -v ON_ERROR_STOP=1 <<'SQL'
create table public.sc_requests(
 id uuid primary key, created_at timestamptz not null default now(), kind text not null,
 payload jsonb not null, status text not null default 'Neu', commission numeric not null default 0,
 legal_hold boolean not null default false, is_test boolean not null default false
);
SQL
for file in marketplace-v2-schema-draft.sql marketplace-v2-server-extension.sql marketplace-v2-legacy-bridge.sql; do
 psql "$DB_URL" -v ON_ERROR_STOP=1 -f "$root/docs/$file" >/dev/null
done
mkdir -p supabase/functions/gw-v2
cp "$root/supabase/functions/gw-v2/"* supabase/functions/gw-v2/
cat >"$tmp/edge.env" <<'ENV'
GW_V2_STAGING_ENABLED=true
GW_V2_ORIGIN=http://127.0.0.1:8765
GW_V2_TED_ENABLED=true
GW_V2_TED_MAX_PAGES=1
GW_V2_TED_PAGE_SIZE=10
GW_V2_IMPORT_SECRET=local-fixture-import-secret-not-for-production
ENV
psql "$DB_URL" -v ON_ERROR_STOP=1 -c "update gewerkora_v2.settings set staging_enabled=true; update gewerkora_v2.sources set enabled=true,allow_display=true where name='TED'; notify pgrst,'reload schema';" >/dev/null
sb functions serve --help >/dev/null
sb functions serve gw-v2 --no-verify-jwt --env-file "$tmp/edge.env" >"$tmp/edge.log" 2>&1 &
edge=$!
export GW_LOCAL_API="$API_URL" GW_LOCAL_KEY="$ANON_KEY" GW_LOCAL_DB="$DB_URL"
python "$root/tests/gw-v2-supabase-local.py" || { tail -35 "$tmp/edge.log" | sed -E 's/eyJ[A-Za-z0-9._-]+/[redacted]/g; s/sb_(secret|publishable)_[A-Za-z0-9_-]+/[redacted]/g'; exit 1; }
kill "$edge" 2>/dev/null || true
