# FormFlow — Phase 0: Production Architecture & Release Specification

**Status:** Approved for Build  
**Target Environment:** Single Ubuntu Linux VM (Docker + Docker Compose)  
**Repository:** `Fred010/FormFlow`  

---

## 1. System Architecture & Tier Boundaries (Section 2.1)

![FormFlow Production Architecture](./architecture-diagram.png)

### Hosting Decision: Single VM vs. Multi-VM
All three containers run on a **single Linux VM** connected over a private Docker bridge network (`formflow-net`).
* **Why not two VMs:** The client explicitly ruled out paying for a second environment prior to the investor demo. Splitting tiers across two VMs breaks local Docker DNS resolution, adds cross-host network latency between Express and PostgreSQL, and introduces firewall complexity without providing true high availability.
* **Why containers instead of bare-metal processes:** Containers enforce process, filesystem, and dependency isolation while sharing the host kernel—giving us deterministic builds without hypervisor overhead.

### Service Boundaries

| Tier | Service Name | Runtime & Artifacts | Exposed Ports | Isolation Rationale |
| :--- | :--- | :--- | :--- | :--- |
| **Presentation & Edge Proxy** | `formflow-frontend` | Nginx (`1.27-alpine`) serving compiled Vite assets (`frontend/dist`) | `80:80` (Public) | Static assets require zero Node.js runtime memory. Nginx terminates external HTTP traffic, serves static files directly, and reverse-proxies `/api/*` to `backend:4000`—eliminating browser CORS issues and hiding internal ports. |
| **Application API** | `formflow-backend` | Node.js (`20-alpine`) running compiled TypeScript (`backend/dist`, Express 5) | `4000` (Internal only) | Business logic iterates fastest ahead of demo day. Isolating the API container allows zero-data-loss restarts and instant version rollbacks without rebuilding static assets or dropping database storage. |
| **Data Persistence** | `formflow-db` | PostgreSQL (`16-alpine`) seeded via `database/init.sql` | `5432` (Internal only) | Databases hold state; app containers must remain stateless. Binding PostgreSQL data to a named volume (`pgdata`) guarantees that container recreation during deploys or rollbacks never wipes form submissions. |

---

## 2. Versioning, Traceability & Rollback Protocol (Section 2.2)

### Image Tagging Strategy
Bare `latest` tags are **banned** across CI builds, Docker Hub repositories, and `docker-compose.yml`. Mutable tags make it impossible to audit what code is running or revert deterministically.

Every push to `main` produces two tags per image (`formflow-frontend` and `formflow-backend`):
1. **Immutable Release Tag:** `v1.0.<GITHUB_RUN_NUMBER>-<SHORT_SHA>` (e.g., `v1.0.14-fedf24d`)  
   *Guarantees a 1:1 link between a running container, the CI build log, and the exact Git commit.*
2. **Tracking Alias:** `prod-current`  
   *Updated only after the SSH deploy step succeeds. Used strictly for human visibility on Docker Hub—never referenced in `docker-compose.yml` or rollback commands.*

### Live Production Verification
Anyone on the team can verify the active production release in under 10 seconds using either method:
* **HTTP Health Check (No SSH required):**
  ```bash
  curl -s http://<VM_PUBLIC_IP>/api/health
  ```
  The Express `/api/health` endpoint reads `APP_VERSION` and `GIT_SHA` injected at deploy time and returns the live release tag alongside PostgreSQL connection status.
* **Host Container Audit (Via SSH):**
  ```bash
  docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
  ```
  Outputs the exact pinned image tags currently executing on the host.

### Rollback Runbook (< 30 Seconds)
If a release introduces a regression before the investor demo:
1. **Locate Last Known-Good Tag:** Check Docker Hub or the previous green GitHub Actions run (e.g., `v1.0.13-030d89b`).
2. **SSH into Production Host:**
   ```bash
   ssh <VM_USER>@<VM_PUBLIC_IP> && cd /opt/formflow
   ```
3. **Revert Target Tag & Recreate Containers:**
   ```bash
   sed -i 's/^IMAGE_TAG=.*/IMAGE_TAG=v1.0.13-030d89b/' .env
   docker compose up -d --no-build
   ```
   *Note: `--no-build` forces Docker Compose to use the pre-built image from Docker Hub/local cache, leaving `formflow-db` and the `pgdata` volume untouched.*
4. **Confirm Recovery:**
   ```bash
   curl -i http://localhost/api/health
   ```
   Verify HTTP `200 OK` and confirm `version` matches `v1.0.13-030d89b`.

---

## 3. Secrets & Configuration Management (Section 2.3)

**Hard Rule:** Zero credentials, tokens, or `.env` files are committed to Git or baked into `Dockerfile` layers (`ENV` / `ARG`).

### Secret Inventory & Injection Flow

| Key / Credential | Scope | Storage Location | Injection Mechanism |
| :--- | :--- | :--- | :--- |
| `DOCKERHUB_USERNAME` | CI/CD | GitHub Repository Secrets | Passed to `docker/login-action` and image tag interpolation in Actions. |
| `DOCKERHUB_TOKEN` | CI/CD | GitHub Repository Secrets | Scoped read/write access token used exclusively by GitHub Actions. |
| `VM_HOST`, `VM_USER`, `VM_SSH_KEY` | CI/CD | GitHub Repository Secrets | Consumed in memory by the SSH deploy step; never written to disk in CI. |
| `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB` | Runtime (DB & API) | `/opt/formflow/.env` (`chmod 600`) | Read at container startup by `docker-compose.yml` via `env_file`. |
| `CORS_ORIGIN` | Runtime (API) | `/opt/formflow/.env` (`chmod 600`) | Injected into `formflow-backend` to lock cross-origin requests to the VM IP/domain. |
| `APP_VERSION`, `GIT_SHA` | Runtime Metadata | `/opt/formflow/.env` (updated by CI) | Injected into `formflow-backend` so `/api/health` reports the live version. |

### Defense-in-Depth Checks
* `.gitignore` explicitly blocks `.env`, `backend/.env`, and `frontend/.env`.
* Both `frontend/` and `backend/` will include a `.dockerignore` file excluding `.env*`, `node_modules`, and `.git` so local secrets can never leak into a Docker build context.
* On the Linux VM, `/opt/formflow/.env` is owned by the deploy user with `600` permissions (`rw-------`).

