# OpenFn Lightning — Air-Gapped Installation Runbook

**Audience:** Linux administrator (comfortable with SSH and config files; no Docker experience required).

**Goal:** Install OpenFn Lightning on a server with **no internet access**, using a pre-built bundle transferred by USB or SCP.

---

## What you will do

1. Verify the bundle was not corrupted during transfer.
2. Load pre-packaged software (Docker images) and start the application.
3. Run a single check that prints **PASS** or **FAIL**.

---

## Before you start

Confirm on the **air-gapped server**:

| Requirement | How to check |
|-------------|----------------|
| Ubuntu 22.04 (or similar) | `lsb_release -a` |
| Docker Engine installed | `docker --version` |
| Docker Compose v2 installed | `docker compose version` |
| At least 20 GB free disk | `df -h /` |
| Bundle files copied to the server | You have `deployment-bundle.tar.gz` and `deployment-bundle.sha256` |

You do **not** need to install Docker as part of this runbook if it is already present.

---

## Step 1 — Verify the transfer

On the air-gapped server, go to the folder where you copied the bundle files.

```bash
cd /path/to/bundle-files
sha256sum -c deployment-bundle.sha256
```

**Expected:** `deployment-bundle.tar.gz: OK`

If this fails, the file was corrupted or incomplete. Re-copy from the USB or jump host and try again. **Do not continue.**

Extract the bundle:

```bash
mkdir -p openfn-install && cd openfn-install
tar -xzf ../deployment-bundle.tar.gz
cd bundle
```

Verify files inside the bundle:

```bash
sha256sum -c checksums.txt
```

**Expected:** every line shows `OK`.

---

## Step 2 — Install

Make scripts executable and run the installer:

```bash
chmod +x install.sh verify.sh gen-secrets.sh
./install.sh
```

**What this does (in plain language):**

- **Loads images** — Imports the application and database software from `images.tar` into Docker (like installing programs from a USB stick).
- **Creates secrets** — Generates passwords and encryption keys **on this server only** (saved in `.env`).
- **Starts the database** — Brings up PostgreSQL and waits until it is ready.
- **Updates the database schema** — Runs Lightning’s one-time database setup.
- **Starts Lightning and the worker** — Runs the web application and job worker.
- **Runs verification** — Calls `./verify.sh` automatically.

This step can take **10–20 minutes** while images load.

---

## Step 3 — Confirm success (YES or NO)

Run the verification script:

```bash
./verify.sh
```

| Output | Meaning |
|--------|---------|
| `PASS: OpenFn Lightning is operational` | **YES** — Installation succeeded |
| `FAIL: ...` | **NO** — Installation did not succeed; read the message and see [Troubleshooting](#troubleshooting) |


---

## Step 4 — Access the web interface

If verification passed, open a browser on a machine that can reach the server:

```text
http://<SERVER-IP>:4000
```

Replace `<SERVER-IP>` with the server’s address (e.g. `192.168.1.50`).

If you cannot connect:

1. Edit `.env` and set `URL_HOST` to the server IP or hostname.
2. Ensure `LISTEN_ADDRESS=0.0.0.0` and `LIGHTNING_EXTERNAL_PORT=0.0.0.0:4000` (defaults in the template).
3. Restart: `docker compose down && docker compose up -d`
4. Run `./verify.sh` again.

Create the first user account via the sign-up page if `ALLOW_SIGNUP=true` (default for first install).

---

## Troubleshooting

### General commands

```bash
docker compose ps          # Is each service "running"?
docker compose logs web    # Web application log
docker compose logs postgres
docker compose logs worker
```

Stop everything:

```bash
docker compose down
```

Start again:

```bash
docker compose up -d
./verify.sh
```

---

## Failure scenario: PostgreSQL volume permissions

This is a common issue when Docker creates a data volume the database user cannot write to.

### Symptoms

- `./verify.sh` prints `FAIL: Database is not accepting connections` or postgres is not running.
- `docker compose ps` shows `postgres` **restarting** or **exited**.
- In logs:

```bash
docker compose logs postgres
```

You may see **Permission denied** under `/var/lib/postgresql/data`.

### Diagnosis

```bash
docker compose ps postgres
docker compose logs postgres --tail 50
```

If you see permission errors, continue to **Resolution**.

### Resolution

1. Stop all services:

```bash
docker compose down
```

2. Remove the broken volume (this deletes local database data — only do this on a **fresh install**):

```bash
docker volume rm bundle_postgres 2>/dev/null || docker volume rm $(docker volume ls -q | grep postgres) 
```

If the volume name differs, list volumes:

```bash
docker volume ls
```

Remove the volume that corresponds to this compose project’s `postgres` data.

3. Re-run install (will recreate database):

```bash
rm -f .env
./install.sh
```

### Re-validation

```bash
./verify.sh
```

**Expected:** `PASS: OpenFn Lightning is operational` → **YES**

---

## Upgrades

For version upgrades (e.g. v2.16 → v2.20), obtain a new bundle from OpenFn, transfer it, and follow their upgrade runbook. Back up the database volume before upgrading. See `DECISIONS.md` in this repository for patch vs minor upgrade notes.

---

## Getting help

When you **choose** to involve OpenFn or a vendor, you may export diagnostics over USB/SCP. Nothing is sent automatically—the ministry controls what leaves the network.

**Safe to share:**

```bash
./verify.sh
docker compose ps
docker compose logs web --tail 100
docker compose logs postgres --tail 50
docker compose logs worker --tail 50
```

**Never share:** `.env` (passwords and keys), database dumps with patient/workflow data unless policy allows.

To save logs to a file for transfer:

```bash
docker compose logs --no-color > /tmp/lightning-diagnostics.txt 2>&1
```

Review the file before copying off-site; redact hostnames or identifiers if required by policy.
