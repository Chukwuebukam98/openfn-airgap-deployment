# Assumptions

- Ubuntu 22.04 LTS with Docker Engine and Docker Compose v2 plugin already installed.
- Air-gapped server has **no outbound internet**; images are loaded from `images.tar` only.
- **Internal LAN access is permitted:** other ministry systems may reach Lightning on the LAN; observability and UI are designed for that boundary, not for public-internet exposure.
- **Support diagnostics** are ministry-initiated (manual log export), not automated outbound telemetry.
- Ministry IT can use SSH, edit files, and run shell scripts; no prior Docker experience required.
- Single-server deployment: 8 GB RAM, 4 vCPUs, 50 GB SSD.
- GitHub App / OIDC / SMTP are optional and not pre-configured unless ministry adds variables to `.env`.
- `curl` is available on the host for verification (or use `docker compose exec web curl` as fallback in `verify.sh`).
- `python` is availabe on the host for secret generation.
- `sha256sum` is available on the host for checksum validation 
- Latest stable Lightning at bundle build time: **v2.16.6** (see `bundle/VERSIONS.txt`).
