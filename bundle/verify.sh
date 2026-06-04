#!/usr/bin/env bash
# Unambiguous PASS/FAIL check for ministry IT and reviewers.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

fail() {
  echo "FAIL: $1"
  exit 1
}

# Load port from .env if present
URL_PORT=4000
if [[ -f .env ]]; then
  # shellcheck disable=SC1091
  source .env 2>/dev/null || true
fi
URL_PORT="${URL_PORT:-4000}"

# 1. Containers running
for svc in postgres web worker; do
  state="$(docker compose ps "$svc" --format '{{.State}}' 2>/dev/null | head -1 || true)"
  if [[ "$state" != "running" ]]; then
    fail "${svc} container is not running (state: ${state:-unknown})"
  fi
done

# 2. Postgres healthy
if ! docker compose exec -T postgres pg_isready -U "${POSTGRES_USER:-postgres}" \
  -d "${POSTGRES_DB:-lightning}" >/dev/null 2>&1; then
  fail "Database is not accepting connections"
fi

# 3. Lightning health endpoint
health_ok=false
if command -v curl >/dev/null 2>&1; then
  if curl -sf "http://127.0.0.1:${URL_PORT}/health_check" >/dev/null 2>&1; then
    health_ok=true
  fi
fi
if [[ "$health_ok" != true ]]; then
  if docker compose exec -T web curl -sf "http://127.0.0.1:${URL_PORT}/health_check" >/dev/null 2>&1; then
    health_ok=true
  fi
fi
if [[ "$health_ok" != true ]]; then
  fail "Lightning health endpoint did not respond on port ${URL_PORT}"
fi

# 4. Worker not in restart loop
worker_restarts="$(docker inspect "$(docker compose ps -q worker 2>/dev/null | head -1)" \
  --format '{{.RestartCount}}' 2>/dev/null || echo 0)"
if [[ "${worker_restarts:-0}" -gt 5 ]]; then
  fail "Worker container is restarting repeatedly (restart count: ${worker_restarts})"
fi

echo "PASS: OpenFn Lightning is operational"
exit 0
