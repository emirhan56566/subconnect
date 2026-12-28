#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
GW_PUBLIC_SUPABASE_KEY=sb_publishable_fake node scripts/build-hosted-staging.mjs
node --check staging-public/marketplace-staging.js
for f in *-test.cjs;do echo "$f";node --no-warnings "$f";done
cd r81
node --check app.js
node screen-check.cjs
export OPENBLAS_NUM_THREADS=1
python check.py
python acceptance.py
GW_STORAGE=sqlite python test_erp.py
cd ..
node integration/mount-test.mjs
