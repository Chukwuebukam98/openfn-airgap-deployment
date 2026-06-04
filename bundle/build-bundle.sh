#!/usr/bin/env bash
# Build offline deployment bundle on an internet-connected machine (jump host).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

log() { echo "[build-bundle] $*"; }
die() { echo "[build-bundle] ERROR: $*" >&2; exit 1; }

# shellcheck disable=SC1091
source ./VERSIONS.txt

: "${LIGHTNING_IMAGE:?LIGHTNING_IMAGE not set in VERSIONS.txt}"
: "${WS_WORKER_IMAGE:?WS_WORKER_IMAGE not set in VERSIONS.txt}"
: "${POSTGRES_IMAGE:?POSTGRES_IMAGE not set in VERSIONS.txt}"

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

log "Pulling images..."
docker pull "$LIGHTNING_IMAGE"
docker pull "$WS_WORKER_IMAGE"
docker pull "$POSTGRES_IMAGE"

log "Saving images to images.tar..."
docker save -o "$STAGING/images.tar" \
  "$LIGHTNING_IMAGE" \
  "$WS_WORKER_IMAGE" \
  "$POSTGRES_IMAGE"

SCRIPT_FILES=(
  docker-compose.yml
  .env.template
  install.sh
  verify.sh
  gen-secrets.sh
  build-bundle.sh
  VERSIONS.txt
)

for f in "${SCRIPT_FILES[@]}"; do
  [[ -f "$f" ]] || die "Missing required file: $f"
  cp "$f" "$STAGING/"
done

chmod +x "$STAGING"/*.sh

log "Generating checksums.txt..."
(
  cd "$STAGING"
  sha256sum images.tar "${SCRIPT_FILES[@]}" > checksums.txt
)

OUTPUT_TAR="$SCRIPT_DIR/deployment-bundle.tar.gz"
WRAPPER="$(mktemp -d)"
mkdir -p "$WRAPPER/bundle"
cp -a "$STAGING"/. "$WRAPPER/bundle/"
log "Creating ${OUTPUT_TAR}..."
tar -czf "$OUTPUT_TAR" -C "$WRAPPER" bundle
rm -rf "$WRAPPER"

sha256sum "$OUTPUT_TAR" | tee "$SCRIPT_DIR/deployment-bundle.sha256"

log "Done."
log "  Bundle: ${OUTPUT_TAR}"
log "  Verify transfer: sha256sum -c deployment-bundle.sha256"
log "  On air-gapped server: tar -xzf deployment-bundle.tar.gz && cd bundle && ./install.sh"
