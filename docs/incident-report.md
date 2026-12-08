# Post-Mortem & Rollback Report: Production API Upstream 502 Outage

| Field | Detail |
| :--- | :--- |
| **Incident ID** | `INC-2026-1208-01` |
| **Date / UTC Window** | December 8, 2026 (`05:55 UTC – 06:25 UTC`) |
| **Severity** | SEV-1 (Public API unreachable; static UI degraded) |
| **Service Affected** | `formflow-backend` / Edge Reverse Proxy (`/api/*`) |
| **Baseline Green Release** | `v1.0.1-aff9a87` (Commit `aff9a87`) |
| **Faulty Release** | `v1.0.2-079bc05` (Commit `079bc05`) |
| **Restored Release** | `v1.0.1-aff9a87` (Commit `aff9a87`) |
| **Time to Mitigate (MTTR)** | ~12 seconds (via pinned image rollback) |

---

## 0. Baseline Deployment Verification (Pre-Incident)
Prior to the regression, automated CI/CD deployment of release `v1.0.1-aff9a87` succeeded via GitHub Actions, with all three containers healthy and `/api/health` returning `200 OK`.

![Baseline Successful CI/CD Deployment](./screenshots/deploy-success.png)

---

## 1. Symptom
Following push of commit `079bc05` (`v1.0.2-079bc05`), the GitHub Actions deployment workflow failed on the post-deploy health check step, and external requests to `http://20.127.54` began returning **`HTTP/1.1 502 Bad Gateway`** from Nginx.

* **CI/CD Post-Deploy Probe Failure (`v1.0.2-079bc05`):**
  ![GitHub Actions Deploy Failure on v1.0.2-079bc05](./screenshots/incident-failure-502.png)

* **External HTTP Probe & Container Log Symptom:**
  ```text
  \$ curl -i http://20.127.54
  HTTP/1.1 502 Bad Gateway
  Server: nginx/1.27.5
  ```
  ![Symptom: 502 Bad Gateway and Upstream Connection Refused Logs](./screenshots/incident-502.png)

---

## 2. Investigation Trail
1. **CI/CD Pipeline Output (`GitHub Actions`):**  
   Inspected the failed workflow run for `v1.0.2-079bc05`. Docker image builds, Docker Hub pushes, and `docker compose up -d` all succeeded, but the final `curl -fsS http://localhost/api/health` verification failed with exit code `22` (`502 Bad Gateway`).
2. **Host & Container State (`docker ps`):**  
   SSH'd into `20.127.54.124` and checked running containers. All three containers (`formflow-frontend`, `formflow-backend`, `formflow-db`) showed status `Up`, ruling out a VM crash, network outage, or container crash-loop.
3. **Edge Proxy Error Logs (`docker logs --tail 10 formflow-frontend`):**  
   Nginx error logs recorded `connect() failed (111: Connection refused) while connecting to upstream, upstream: "http://172.18.0"`. This ruled out a Docker DNS failure and confirmed the backend refused TCP connections on port `4000`.
4. **Application Container Logs & Compose Config (`docker logs formflow-backend`):**  
   Backend stdout showed Express bound to port `5000` instead of `4000`. Inspecting `/opt/formflow/docker-compose.yml` confirmed commit `079bc05` had changed `PORT=4000` to `PORT=5000`.

---

## 3. Root Cause
Commit `079bc05` changed the `PORT` environment variable passed to `formflow-backend` in `docker-compose.yml` from `4000` to `5000`, causing Express to listen on port `5000` while `frontend/nginx.conf` remained configured to reverse-proxy `/api/*` requests to `http://backend:4000`.

---

## 4. Fix & Rollback Verification
To restore service immediately without waiting for a new CI build cycle, we executed our Phase 0 rollback runbook on the production host—reverting `IMAGE_TAG` in `/opt/formflow/.env` from `v1.0.2-079bc05` back to the last known-good immutable tag `v1.0.1-aff9a87`, restoring `PORT=4000`, and recreating the containers from cached images using `docker compose up -d --no-build`.

* **Before Rollback (`v1.0.2-079bc05`):** `curl -i http://20.127.54` returned `HTTP/1.1 502 Bad Gateway`.
* **After Rollback (`v1.0.1-aff9a87`):** `docker ps` confirmed `v1.0.1-aff9a87` running across both application containers, and `curl -i http://localhost/api/health` returned `HTTP/1.1 200 OK` with `"version": "v1.0.1-aff9a87"`.

![Rollback Execution and Container State (Part 1)](./screenshots/rollback-success-1.png)

![Rollback Health Endpoint 200 OK Verification (Part 2)](./screenshots/rollback-success-2.png)

*(After production traffic recovered, `PORT=4000` and the automated `scripts/rollback.sh` runbook were committed to `main` so subsequent CI/CD runs remain healthy.)*

---

## 5. Design Reflection
Our Phase 0 design made detecting, diagnosing, and recovering from this failure fast and deterministic, though it did not prevent the broken release from briefly reaching live traffic. Enforcing immutable `v1.0.<RUN>-<SHA>` image tags, banning bare `latest` tags, adding a post-deploy `/api/health` check in CI, and isolating PostgreSQL state in the `pgdata` volume allowed us to spot the regression immediately and revert to `v1.0.1-aff9a87` in ~12 seconds with zero data loss. However, because we lacked a staging environment and had no container-level healthcheck on `formflow-backend`, Docker Compose swapped the live container before discovering it was listening on the wrong port. To improve the design, I would add a `healthcheck` directive to `formflow-backend` in `docker-compose.yml` (`wget -qO- http://localhost:4000/api/health || exit 1`) and update `.github/workflows/deploy.yml` to automatically trigger `scripts/rollback.sh` to the previous `IMAGE_TAG` whenever the post-deploy health probe fails.