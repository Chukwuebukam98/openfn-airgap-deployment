#!/usr/bin/env bash
# Generate production secrets on the air-gapped server and write .env from .env.template.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE="${1:-$SCRIPT_DIR/.env.template}"
OUTPUT="${2:-$SCRIPT_DIR/.env}"

[[ -f "$TEMPLATE" ]] || { echo "Template not found: $TEMPLATE" >&2; exit 1; }

export TEMPLATE OUTPUT
python3 <<'PY'
import base64
import os
import secrets
import subprocess
import tempfile
from pathlib import Path

template = Path(os.environ["TEMPLATE"])
output = Path(os.environ["OUTPUT"])

tmpdir = tempfile.mkdtemp()
priv = Path(tmpdir) / "worker_private.pem"
pub = Path(tmpdir) / "worker_public.pem"

subprocess.run(
    ["openssl", "genrsa", "-out", str(priv), "2048"],
    check=True,
    capture_output=True,
)
subprocess.run(
    ["openssl", "rsa", "-in", str(priv), "-pubout", "-out", str(pub)],
    check=True,
    capture_output=True,
)

def b64_pem(path: Path) -> str:
    return base64.b64encode(path.read_bytes()).decode("ascii")

replacements = {
    "__SECRET_KEY_BASE__": secrets.token_hex(64),
    "__POSTGRES_PASSWORD__": secrets.token_urlsafe(24),
    "__PRIMARY_ENCRYPTION_KEY__": base64.b64encode(secrets.token_bytes(32)).decode("ascii"),
    "__WORKER_RUNS_PRIVATE_KEY__": b64_pem(priv),
    "__WORKER_LIGHTNING_PUBLIC_KEY__": b64_pem(pub),
    "__WORKER_SECRET__": secrets.token_hex(32),
}

text = template.read_text()
for placeholder, value in replacements.items():
    text = text.replace(placeholder, value)

output.write_text(text)
os.chmod(output, 0o600)
print(f"Wrote secrets to {output}")
PY
