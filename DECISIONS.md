# Deployment Decisions

Concise rationale for the air-gapped OpenFn Lightning package. Upstream references: [OpenFn/lightning `docker-compose.yml`](https://github.com/OpenFn/lightning/blob/main/docker-compose.yml), [DEPLOYMENT.md](https://github.com/OpenFn/lightning/blob/main/DEPLOYMENT.md).

---

## Question 1: Image handling

**Choice:** `docker pull` on an internet-connected build machine, then `docker save` into `images.tar`, transferred as part of `deployment-bundle.tar.gz`, and `docker load` on the air-gapped server.

**Trade-offs:**

| Approach | Pros | Cons |
|----------|------|------|
| **save/load (chosen)** | No extra services; works with stock Docker; easy for one server | Large tarballs; manual tag discipline; slower than registry pull |
| Portable registry (e.g. registry:2 on USB) | `docker pull` semantics on-site; easier incremental updates | Another container to operate; TLS/auth if hardened |
| Harbor / Nexus | Enterprise features, RBAC, scanning | Heavy for 8 GB RAM; overkill for one ministry |

**Rationale:** The scenario is one server and one administrator who has never used Docker. A single tarball plus checksums matches USB/SCP transfer and minimizes moving parts. OpenFn could reuse the same `build-bundle.sh` in CI to produce versioned artifacts per release.

Images are pinned in `bundle/VERSIONS.txt` (Lightning **v2.16.6**, ws-worker **v1.25.1**, Postgres **15.12-alpine**).

---

## Question 2: Secrets

**Choice:** Secrets are generated **only on the air-gapped server** during `./install.sh` via `gen-secrets.sh` (Python + OpenSSL). The bundle ships `.env.template` with placeholders, not real values.

Alternatives considered:

| Where secrets are created | Pros | Cons |
|---------------------------|------|------|
| **Air-gapped server (chosen)** | Never exist on jump host or in tarball; aligns with “data stays in environment”; one less secret-handling step during USB transfer | First install must succeed on-server; harder to pre-provision identical secrets across sites |
| Internet-connected build host | Could bake a one-time `.env` into a sealed USB payload for repeatable installs | Secrets touch a machine with internet; higher leak risk if bundle is copied; violates strictest reading of sovereignty |
| Central agency HSM / Vault | Best at 20+ sites; audit and rotation | Out of scope for single-ministry 2–3 hour task |

**Why on-target:** The bundle is built on a jump host that *does* have internet. Keeping generation on the ministry server means `SECRET_KEY_BASE`, encryption keys, and worker keys never exist on that build path—only templates and images do. For a single deployment, operational simplicity and minimum exposure outweigh pre-seeding convenience.

**Generated on target:**

- `SECRET_KEY_BASE`, `PRIMARY_ENCRYPTION_KEY` (required for production encryption)
- `POSTGRES_PASSWORD`
- `WORKER_RUNS_PRIVATE_KEY`, `WORKER_LIGHTNING_PUBLIC_KEY`, `WORKER_SECRET` (RSA PEM, base64-encoded per DEPLOYMENT.md)

**Storage:** `.env` beside `docker-compose.yml`, mode `600`. Not committed to git.

**Rotation:** Stop stack (`docker compose down`), regenerate secrets (backup `.env`, run `gen-secrets.sh` on a fresh template or edit keys deliberately), restore DB only if Postgres password unchanged—or update `DATABASE_URL` and Postgres user password in coordination. Worker/Lightning key rotation requires restarting `web` and `worker` together.

**OIDC / SMTP:** Documented as optional manual entries in `.env` when the ministry configures them.

**At 20 deployments:** Use a secrets backend (Ansible Vault, SOPS, or host-specific sealed files), one bundle build per release version, and per-site `.env` generated from templates—never one shared `.env` in git. Consider a minimal private registry mirror at a central agency for image distribution while keeping secrets per site.

---

## Question 3: Updates

**Patch (e.g. v2.16.3 → v2.16.4):**

1. Build new bundle on connected host with updated tags in `VERSIONS.txt`.
2. Transfer and verify checksums.
3. `docker compose down`
4. `docker load -i images.tar`
5. `docker compose up -d`
6. Run migrations if release notes require: `docker compose run --rm web /app/bin/lightning eval "Lightning.Release.migrate()"`
7. `./verify.sh`

**Risk:** Low—bugfixes, security patches; schema changes rare.

**Minor (e.g. v2.16 → v2.17 or v2.20):**

- Same mechanical steps, plus **read release notes** for new env vars, breaking changes, or mandatory migrations.
- **Backup** Postgres volume before upgrade.
- Test in a staging VM with the same bundle process.

**Risk:** Medium—database migrations, config defaults, worker/Lightning compatibility. Pin ws-worker tag to a version known compatible with the Lightning release.

---

## Question 4: Observability

Sovereignty applies to **outbound traffic leaving the ministry’s network** (internet, vendor SaaS, automated telemetry). **Internal LAN access is allowed.** This design assumes the following:

| On the ministry LAN (assumed OK) | Not assumed / not configured by default |
|----------------------------------|----------------------------------------|
| Workstations reach Lightning UI at `http://<server-ip>:4000` (`LISTEN_ADDRESS=0.0.0.0`) | Inbound access from the public internet |
| Optional internal Prometheus/node_exporter scrape of the host (port e.g. 9100) | Outbound scrape to external Grafana/SaaS |
| Internal SMTP relay for cron alerts from `./verify.sh` | `USAGE_TRACKING_ENABLED` → `impact.openfn.org` |
| SSH from admin jump box on LAN | Automated log shipping to OpenFn or third parties |

**Minimum useful monitoring (no continuous outbound telemetry):**

1. **Docker healthchecks** — `postgres`, `web` (`/health_check`), worker `depends_on` web healthy.
2. **Log rotation** — Compose logging `max-size: 10m`, `max-file: 5` to avoid disk exhaustion on 50 GB SSD.
3. **Scheduled `./verify.sh`** — cron daily; alert if exit code ≠ 0 (email only if internal SMTP exists).
4. **`docker compose ps`** and **`docker compose logs --tail`** for ad-hoc diagnosis.

**Sovereignty vs support:** `USAGE_TRACKING_ENABLED=false` disables **automated, continuous** anonymized usage reporting to OpenFn. That is different from **ministry-initiated diagnostic export**: the IT focal point may copy logs or command output to USB/SCP when they choose to engage support—only what they export leaves the environment, on their schedule. The runbook lists safe export commands and warns not to attach `.env`.

**Omitted (time / scope):** Full PromEx/Grafana stack in the default bundle. At scale, a ministry NOC could add node_exporter on the LAN and scrape internally only.

**Detecting failures before escalation:** Restart policies surface crash loops; healthchecks mark `web` unhealthy; daily `verify.sh` catches slow failures (disk full, DB corruption). Worst silent case: disk full—mitigated by log rotation and monitoring `df -h`.

---
