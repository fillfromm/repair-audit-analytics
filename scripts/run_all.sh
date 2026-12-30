#!/usr/bin/env bash
# Rebuild the whole project: data, schema, audit, analytics, Power BI files.
# Tables in the repair_audit database are dropped and created again.
set -euo pipefail
cd "$(dirname "$0")/.."

DB="${DB:-repair_audit}"
PSQL="$(command -v psql || echo /Applications/Postgres.app/Contents/Versions/latest/bin/psql)"

python3 scripts/generate_data.py
mkdir -p data/powerbi
for file in sql/0*.sql; do
    echo "== $file"
    "$PSQL" -X -q -P pager=off -v ON_ERROR_STOP=1 -d "$DB" -f "$file"
done
