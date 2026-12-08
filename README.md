# FormFlow

Form builder and submission management tool, split into three independently deployable tiers:

| Tier | Path | Stack |
| --- | --- | --- |
| Frontend | `frontend/` | React + TypeScript, Vite, Tailwind CSS, Lucide icons (served via Nginx in prod) |
| Backend | `backend/` | Node.js + TypeScript, Express 5, `pg` (raw parameterized SQL) |
| Database | `database/` | PostgreSQL 16-alpine (`init.sql`: schema, indexes, seed form with 2 responses) |

---

## Production Architecture & DevOps Deliverables

FormFlow is containerized and deployed on an Ubuntu 24.04 Linux VM (`20.127.54.124`) via Docker Compose and an automated GitHub Actions CI/CD pipeline.

![FormFlow 3-Tier Architecture](./docs/architecture-diagram.png)

### Project Documentation & Artifacts

| Deliverable | Path | Summary |
| --- | --- | --- |
| **Phase 0 Design Worksheet** | [`docs/phase-0-design.md`](./docs/phase-0-design.md) | Tier isolation rationale, immutable tagging & rollback design, and secrets plan. |
| **Architecture Diagram** | [`docs/architecture-diagram.png`](./docs/architecture-diagram.png) | Network boundaries (`formflow-net`), Nginx reverse proxy routing, and volume persistence. |
| **Incident & Rollback Report** | [`docs/incident-report.md`](./docs/incident-report.md) | Post-mortem (`INC-2026-1208-01`) with CI probe failure, `502` logs, and rollback screenshots. |
| **Container & Compose Specs** | [`frontend/Dockerfile`](./frontend/Dockerfile), [`frontend/nginx.conf`](./frontend/nginx.conf), [`backend/Dockerfile`](./backend/Dockerfile), [`docker-compose.yml`](./docker-compose.yml) | Multi-stage Alpine builds, dynamic DNS reverse proxy, and `pg_isready` healthchecks. |
| **CI/CD Pipeline** | [`.github/workflows/deploy.yml`](./.github/workflows/deploy.yml) | Builds, tags (`v1.0.<RUN>-<SHA>`), pushes to Docker Hub, deploys via SSH, and verifies `/api/health`. |
| **Automation & Ops Scripts** | [`scripts/`](./scripts/) | `provision-azure-vm.sh`, `setup-vm-host.sh`, `build-and-push.sh`, and `rollback.sh`. |

### Release Versioning & Rollback
Bare `latest` tags are banned across all builds and deployments. Every push to `main` builds and pushes an immutable release tag (`v1.0.<GITHUB_RUN_NUMBER>-<SHORT_SHA>`, e.g., `v1.0.1-aff9a87`) alongside a `prod-current` tracking alias.

* **Verify live production release:** `curl -s http://20.127.54`
* **Execute deterministic rollback (< 15s):**
  ```bash
  ./scripts/rollback.sh v1.0.1-aff9a87
  ```

---

## Containerized Full-Stack Run (Docker Compose)

1. **Create a root `.env` file** (excluded via `.gitignore`):
   ```env
   DOCKERHUB_USERNAME=fredbaafi101
   IMAGE_TAG=v1.0.0-local
   GIT_SHA=localdev
   POSTGRES_USER=formflow_admin
   POSTGRES_PASSWORD=local_dev_password_123
   POSTGRES_DB=formflow
   CORS_ORIGIN=http://localhost
   ```

2. **Build and boot all three containers together:**
   ```bash
   docker compose up -d --build
   curl -i http://localhost/api/health
   ```
   Open `http://localhost` in your browser.

---

## Local Development Quick Start (Without App Containers)

```bash
# 1. Database (any Postgres 13+; Docker example): spin up for the database container
docker run -d --name formflow-db -p 5432:5432 \
  -e POSTGRES_USER=formflow -e POSTGRES_PASSWORD=formflow -e POSTGRES_DB=formflow \
  -v "\$PWD/database/init.sql:/docker-entrypoint-initdb.d/init.sql:ro" postgres:16-alpine
# or: psql "\$DATABASE_URL" -f database/init.sql
# verify the container is running: docker ps

# 2. Env files
backend/.env
frontend/.env

# 3. Install + run both tiers (frontend :5173, backend :4000)
npm run install:all
npm run dev
```

When everything works, open `http://localhost:5173` in your browser. Vite proxies `/api` to `http://localhost:4000` in dev.

---

## Configuration

**Backend** (`backend/.env`): `PORT` (default `4000`), `DATABASE_URL`, `APP_VERSION`, `GIT_SHA`, `CORS_ORIGIN` (comma-separated; empty allows all).  
The API retries the database connection with exponential backoff (10 attempts) before listening.

**Frontend** (`frontend/.env`): `VITE_API_URL` (default `/api`), `VITE_APP_VERSION` (default `dev`).

---

## API

| Method | Path | Description |
| --- | --- | --- |
| GET | `/api/health` | Status, DB connectivity, version, commit |
| GET | `/api/forms` | All forms with `response_count` |
| POST | `/api/forms` | Create form + ordered fields (one transaction) |
| GET | `/api/forms/:slug` | Form metadata + ordered `form_fields` |
| DELETE | `/api/forms/:id` | Delete form (cascades) |
| POST | `/api/forms/:slug/submissions` | Validate + store a submission (one transaction) |
| GET | `/api/forms/:id/submissions` | `{ form, fields, submissions[] }`, answers keyed by `field_id` |

`POST /api/forms` body:

```json
{
  "title": "Event RSVP",
  "description": "Optional",
  "fields": [
    { "label": "Name", "field_type": "short_text", "is_required": true },
    { "label": "Meal", "field_type": "radio", "options": ["Veg", "Chicken"] }
  ]
}
```

`POST /api/forms/:slug/submissions` body: `{ "answers": { "<field_id>": "text" | 42 | ["a", "b"] } }`.  
Validation errors return `422` with `details` keyed by `field_id`.

Field types: `short_text`, `long_text`, `number`, `select`, `radio`, `checkbox`.

---

## Scripts

- `npm run dev`: backend + frontend via `concurrently`
- `npm run build`: compile backend to `backend/dist`, build frontend to `frontend/dist`
- `npm run typecheck`: type-check both tiers
- `./scripts/build-and-push.sh`: build and push versioned images (`v1.0.0-<SHA>` + `prod-current`) to Docker Hub
- `./scripts/provision-azure-vm.sh`: provision Ubuntu 24.04 VM and open port `80` on Azure
- `./scripts/setup-vm-host.sh`: install Docker Engine, Docker Compose v2, and `/opt/formflow` on the VM
- `./scripts/rollback.sh <TAG>`: roll back production VM to a pinned Docker Hub image tag