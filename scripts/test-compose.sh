#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Isolate this smoke test from the developer's data, keys and published ports.
project="sbtest-$(openssl rand -hex 8)"
export STUDDY_API_PORT=0 STUDDY_DB_PORT=0
POSTGRES_PASSWORD=$(openssl rand -hex 24)
Jwt__Key=$(openssl rand -hex 32)
export POSTGRES_PASSWORD Jwt__Key
compose() { docker compose --env-file /dev/null -p "$project" -f compose.yaml "$@"; }
cleanup() { compose down -v --remove-orphans --rmi local; }
trap cleanup EXIT
compose up -d --build api
base="http://$(compose port api 8080)"
curl -fsS --max-time 5 --retry 20 --retry-delay 2 --retry-all-errors "$base/health/ready" | jq -e '.status == "ok"'
curl -fsS "$base/swagger/v1/swagger.json" | jq -e '.paths["/api/v1/study-modes"].get.operationId == "listModes"'
# Re-applying migrations must not duplicate seed rows or require stopping the API.
compose run --rm --no-deps migrate
first=$(curl -fsS "$base/api/v1/study-modes?limit=1")
cursor=$(jq -er 'select(.items[0].code == "exchange") | .nextCursor | select(length > 0)' <<< "$first")
curl -fsSG --data-urlencode "cursor=$cursor" "$base/api/v1/study-modes" |
  jq -e '(.items | map(.code)) == ["together"] and .nextCursor == null'
