#!/usr/bin/env bash
# Install OpenFn Lightning from an offline bundle on the air-gapped server.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

log() { echo "[install] $*"; }
die() { echo "[install] ERROR: $*" >&2; exit 1; }

# --- Verify bundle integrity ---
if [[ -f checksums.txt ]]; then
  log "Verifying file checksums..."
  sha256sum -c checksums.txt || die "Checksum verification failed. Re-transfer the bundle."
else
  log "WARNING: checksums.txt not found; skipping per-file verification."
fi

if [[ ! -f images.tar ]]; then
  die "images.tar not found. Run build-bundle.sh on an internet-connected machine first."
fi

# --- Load images ---
log "Loading Docker images (this may take several minutes)..."
docker load -i images.tar

# --- Environment / secrets ---
if [[ ! -f .env ]]; then
  log "Creating .env from template and generating secrets on this server..."
  TEMPLATE="$SCRIPT_DIR/.env.template" OUTPUT="$SCRIPT_DIR/.env" ./gen-secrets.sh
else
  log "Using existing .env (secrets not regenerated)."
fi

# Ensure required vars are set
grep -q '^POSTGRES_PASSWORD=.' .env || die "POSTGRES_PASSWORD missing in .env"
grep -q '^SECRET_KEY_BASE=.' .env || die "SECRET_KEY_BASE missing in .env"

# --- Start database ---
log "Starting PostgreSQL..."
docker compose up -d postgres

log "Waiting for PostgreSQL to become healthy..."
for i in $(seq 1 60); do
  if docker compose exec -T postgres pg_isready -U "$(grep '^POSTGRES_USER=' .env | cut -d= -f2- || echo postgres)" \
    -d "$(grep '^POSTGRES_DB=' .env | cut -d= -f2- || echo lightning)" >/dev/null 2>&1; then
    break
  fi
  if [[ "$i" -eq 60 ]]; then
    die "PostgreSQL did not become ready in time. See: docker compose logs postgres"
  fi
  sleep 2
done

# --- Migrations (prod image) ---
log "Running database migrations..."
docker compose run --rm web /app/bin/lightning eval "Lightning.Release.migrate()"

# --- Start full stack ---
log "Starting Lightning and worker..."
docker compose up -d

log "Waiting for services to start (up to 3 minutes)..."
sleep 15

# --- Verify ---
if ./verify.sh; then
  log "Installation complete."
else
  die "Installation finished but verification failed. Run ./verify.sh and see RUNBOOK.md."
fi
