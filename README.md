# OpenFn Lightning — Air-Gapped Deployment Package

Submission for the OpenFn DevOps technical task: a **transferable bundle** and **runbook** so a ministry IT administrator can deploy Lightning on Ubuntu 22.04 without internet access and without assistance.

## Overview

```mermaid
flowchart LR
  subgraph build [Internet-connected host]
    BB[build-bundle.sh]
  end
  subgraph artifact [Artifact]
    TGZ[deployment-bundle.tar.gz]
  end
  subgraph site [Air-gapped server]
    INS[install.sh]
    VER[verify.sh]
  end
  BB --> TGZ
  TGZ -->|USB or SCP| INS
  INS --> VER
```

| Document | Audience |
|----------|----------|
| [RUNBOOK.md](RUNBOOK.md) | Ministry IT — install and PASS/FAIL check |
| [DECISIONS.md](DECISIONS.md) | OpenFn reviewers — trade-offs (4 questions) |
| [ASSUMPTIONS.md](ASSUMPTIONS.md) | Documented assumptions |

**Bundle contents** (produced by `bundle/build-bundle.sh`):

- `images.tar` — `openfn/lightning`, `openfn/ws-worker`, `postgres` (pinned in `VERSIONS.txt`)
- Production `docker-compose.yml` (derived from [upstream compose](https://github.com/OpenFn/lightning/blob/main/docker-compose.yml))
- `install.sh`, `verify.sh`, `gen-secrets.sh`, checksums

## Quick start

On a machine **with Docker and internet**:

```bash
cd bundle
./build-bundle.sh
```

On the **target server** (or same machine simulating air-gap after build & copy of the build artifact to the server):

```bash
mkdir test-install && cd test-install
tar -xzf ../bundle/deployment-bundle.tar.gz
cd bundle
sha256sum -c checksums.txt
./install.sh
./verify.sh   # expect: PASS: OpenFn Lightning is operational
```

## Testing methodology

1. **Build** — Run `build-bundle.sh` on a connected Linux host; confirm `deployment-bundle.sha256` verifies.
2. **Transfer** — Use SCP/USB to move bundled artefact to simulation airgapped server.
3. **Install** — Extract tarball in a clean directory; `cd bundle`; run `install.sh` (requires Docker, ~4 GB+ free for images).
4. **Verify** — `verify.sh` must exit 0 and print `PASS`; `curl -sf http://127.0.0.1:4000/health_check` must succeed.
5. **Sovereignty** — Confirm `.env` contains `USAGE_TRACKING_ENABLED=false` (this disables remote monitring metrics).
6. **Idempotency** — Re-run `install.sh` with existing `.env`; should not regenerate secrets.

## Validation checklist

- [ ] Bundle builds without committing `images.tar` to git
- [ ] Checksums verify after transfer
- [ ] Install completes without registry access
- [ ] `verify.sh` gives unambiguous PASS/FAIL
- [ ] Runbook avoids developer jargon

## Upstream sources

| Source | Use |
|--------|-----|
| [OpenFn/lightning `docker-compose.yml`](https://github.com/OpenFn/lightning/blob/main/docker-compose.yml) | Service layout, health check path, Postgres image |
| [DEPLOYMENT.md](https://github.com/OpenFn/lightning/blob/main/DEPLOYMENT.md) | Env vars, migrations, worker keys, telemetry |
| [GitHub release v2.16.6](https://github.com/OpenFn/lightning/releases/tag/v2.16.6) | Pinned Lightning version |

## Repository layout

```text
openfn-airgap-deploy/
├── README.md
├── RUNBOOK.md
├── DECISIONS.md
├── ASSUMPTIONS.md
└── bundle/
    ├── build-bundle.sh
    ├── install.sh
    ├── verify.sh
    ├── gen-secrets.sh
    ├── docker-compose.yml
    ├── .env.template
    └── VERSIONS.txt
```

## Time spent
2 hours 10 minutes (Start Time: June 4th 8:40 AM, End Time: June 4 10:50 AM)
