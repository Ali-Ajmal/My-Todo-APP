# To-Do App — React + Express + Amazon DocumentDB

A full-stack to-do list application:

| Layer     | Tech                                   |
|-----------|----------------------------------------|
| Frontend  | React 18 + Vite                        |
| Backend   | Node.js 18+ / Express 5 REST API       |
| Database  | Amazon DocumentDB (MongoDB-compatible) |

Features: add, edit (double-click), complete/uncomplete, delete, filter (All / Active / Completed), clear completed, health check endpoint, Docker setup.

**CI/CD:** GitHub Actions runs the tests on every push and pull request. Merging to `main` deploys to an AWS EC2 instance behind Nginx, with a `/health` check and automatic rollback. Setup steps are in **[DEPLOYMENT.md](DEPLOYMENT.md)**.

---

## Architecture

```
┌──────────────┐   HTTP /api/*   ┌──────────────────┐   TLS :27017   ┌──────────────────────┐
│ React (Vite) │ ──────────────► │  Express API     │ ─────────────► │  Amazon DocumentDB   │
│  browser     │                 │  (EC2/ECS/etc.)  │                │  cluster (in a VPC)  │
└──────────────┘                 └──────────────────┘                └──────────────────────┘
```

> **Important:** DocumentDB clusters are only reachable from **inside their VPC**. The backend must run in the same VPC (EC2, ECS, EKS, Lambda in VPC) — or, for local development, connect through an SSH tunnel via a bastion/EC2 host (see below).

---

## Project structure

```
todo-app/
├── backend/
│   ├── src/
│   │   ├── server.js          # Express app, middleware, startup/shutdown
│   │   ├── db.js              # DocumentDB connection (TLS, retryWrites=false)
│   │   └── routes/todos.js    # CRUD routes
│   ├── certs/                 # put global-bundle.pem here
│   ├── .env.example
│   ├── Dockerfile
│   └── package.json
├── frontend/
│   ├── src/
│   │   ├── App.jsx            # main UI + state
│   │   ├── api.js             # fetch wrapper for the API
│   │   ├── components/        # TodoForm, TodoItem
│   │   └── App.css
│   ├── nginx.conf             # serves the build + proxies /api in Docker
│   ├── vite.config.js         # dev proxy /api -> localhost:5000
│   ├── Dockerfile
│   └── package.json
├── docker-compose.yml         # local stack (MongoDB stand-in + API + UI)
└── README.md
```

---

## Prerequisites

- Node.js **18+** and npm
- An Amazon DocumentDB cluster (or Docker, to run locally against MongoDB)
- For local dev against DocumentDB: an EC2 instance in the same VPC to tunnel through

---

## 1. Set up Amazon DocumentDB

1. **Create the cluster** — AWS Console → Amazon DocumentDB → *Create cluster*. Choose an instance class, set the master username/password, and pick the VPC + subnets.
2. **Security group** — allow inbound **TCP 27017** from the security group of whatever runs the backend (EC2/ECS tasks/bastion). Don't open it to `0.0.0.0/0`.
3. **Get the endpoint** — Cluster → *Connectivity & security* → copy the **cluster endpoint**, e.g.
   `my-cluster.cluster-abc123xyz.us-east-1.docdb.amazonaws.com`
4. **Download the CA certificate** (TLS is enabled by default):
   ```bash
   cd backend
   curl -o certs/global-bundle.pem https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem
   ```

No need to create the database or collection — the app creates `todoapp.todos` (and an index on `createdAt`) on first start.

---

## 2. Run the backend

```bash
cd backend
cp .env.example .env      # then edit .env
npm install
npm run dev               # auto-restarts on changes (or: npm start)
```

### `.env` for DocumentDB (backend running inside the VPC)

```env
PORT=5000
CORS_ORIGIN=http://localhost:5173
DB_NAME=todoapp
MONGODB_URI=mongodb://myuser:mypassword@my-cluster.cluster-abc123xyz.us-east-1.docdb.amazonaws.com:27017/?replicaSet=rs0&readPreference=secondaryPreferred&retryWrites=false
DB_TLS=true
DB_TLS_CA_FILE=./certs/global-bundle.pem
DB_TLS_ALLOW_INVALID_HOSTNAMES=false
```

> URL-encode the password if it has special characters (`@` → `%40`, `:` → `%3A`, `/` → `%2F`, `#` → `%23`).

### `.env` for DocumentDB from your laptop (SSH tunnel)

Open a tunnel through an EC2 host in the cluster's VPC:

```bash
ssh -i my-key.pem -N -L 27017:my-cluster.cluster-abc123xyz.us-east-1.docdb.amazonaws.com:27017 ec2-user@<ec2-public-ip>
```

Then, in another terminal, use `localhost` and allow the hostname mismatch:

```env
MONGODB_URI=mongodb://myuser:mypassword@localhost:27017/?directConnection=true&retryWrites=false
DB_TLS=true
DB_TLS_CA_FILE=./certs/global-bundle.pem
DB_TLS_ALLOW_INVALID_HOSTNAMES=true
```

> `directConnection=true` is used instead of `replicaSet=rs0` because through a tunnel the driver can only reach the one forwarded host.

### `.env` for plain local MongoDB (no AWS)

```env
MONGODB_URI=mongodb://localhost:27017
DB_TLS=false
```

Check it's up:

```bash
curl http://localhost:5000/health
# {"status":"ok","db":"up"}
```

---

## 3. Run the frontend

```bash
cd frontend
npm install
npm run dev
```

Open **http://localhost:5173**. In dev, Vite proxies `/api/*` to `http://localhost:5000`, so no CORS setup is needed.

For a production build:

```bash
npm run build      # output in frontend/dist
```

If the API is on a different domain, set `VITE_API_URL` before building (e.g. `VITE_API_URL=https://api.example.com npm run build`) and add the frontend origin to the backend's `CORS_ORIGIN`.

---

## 4. Run everything with Docker

### Local stack (MongoDB stand-in, no AWS)

```bash
docker compose up --build
```

- UI → http://localhost:8080
- API → http://localhost:5000

The compose file uses `mongo:5.0`, which matches the DocumentDB 5.0 API surface closely enough for local development.

### Run with Docker against DocumentDB

The backend image already downloads `global-bundle.pem` to `/app/certs/` and sets `DB_TLS_CA_FILE`. On a host inside the VPC:

```bash
docker build -t todo-backend ./backend
docker run -d -p 5000:5000 \
  -e MONGODB_URI='mongodb://myuser:mypassword@<cluster-endpoint>:27017/?replicaSet=rs0&readPreference=secondaryPreferred&retryWrites=false' \
  -e DB_TLS=true \
  -e DB_NAME=todoapp \
  -e CORS_ORIGIN='https://your-frontend-domain.com' \
  todo-backend
```

In production, store `MONGODB_URI` (or the username/password) in **AWS Secrets Manager** or **SSM Parameter Store** and inject it into the ECS task / EC2 environment rather than hard-coding it.

---

## Environment variables

### Backend

| Variable                         | Default                 | Description |
|----------------------------------|-------------------------|-------------|
| `PORT`                           | `5000`                  | API port |
| `CORS_ORIGIN`                    | `*`                     | Comma-separated allowed origins |
| `MONGODB_URI`                    | —                       | **Required.** DocumentDB / MongoDB connection string |
| `DB_NAME`                        | `todoapp`               | Database name |
| `DB_TLS`                         | —                       | `true` for DocumentDB |
| `DB_TLS_CA_FILE`                 | —                       | Path to `global-bundle.pem` |
| `DB_TLS_ALLOW_INVALID_HOSTNAMES` | `false`                 | `true` only when using an SSH tunnel |
| `DB_MAX_POOL_SIZE`               | `10`                    | Driver connection pool size |

### Frontend

| Variable       | Default | Description |
|----------------|---------|-------------|
| `VITE_API_URL` | empty   | API base URL. Leave empty when the API is served on the same domain under `/api` |

---

## API reference

Base path: `/api/todos`

| Method | Path                    | Body                                   | Response |
|--------|-------------------------|----------------------------------------|----------|
| GET    | `/api/todos`            | — (optional `?status=all\|active\|completed`) | `200` list of todos |
| GET    | `/api/todos/:id`        | —                                      | `200` todo / `404` |
| POST   | `/api/todos`            | `{ "title": "Buy milk" }`              | `201` created todo |
| PATCH  | `/api/todos/:id`        | `{ "title"?: string, "completed"?: boolean }` | `200` updated todo |
| DELETE | `/api/todos/:id`        | —                                      | `204` / `404` |
| DELETE | `/api/todos/completed`  | —                                      | `200` `{ "deleted": n }` |
| GET    | `/health`               | —                                      | `200` ok / `503` db down |

Todo shape:

```json
{
  "id": "6750f2a1c9e77b2d4c1a9f10",
  "title": "Buy milk",
  "completed": false,
  "createdAt": "2026-12-02T15:00:00.000Z",
  "updatedAt": "2026-12-02T15:00:00.000Z"
}
```

Quick test with curl:

```bash
curl -X POST http://localhost:5000/api/todos -H "Content-Type: application/json" -d '{"title":"Learn DocumentDB"}'
curl http://localhost:5000/api/todos
```

---

## DocumentDB notes & troubleshooting

| Symptom | Likely cause / fix |
|---------|--------------------|
| `Server selection timed out` | Backend isn't in the cluster's VPC, or the security group doesn't allow 27017 from the backend. Use an SSH tunnel for local dev. |
| `Retryable writes are not supported` | Add `retryWrites=false` to the URI (the app also sets it in the driver options). |
| `self signed certificate in certificate chain` / TLS errors | `DB_TLS_CA_FILE` path is wrong or the file is missing. Re-download `global-bundle.pem`. |
| `Hostname/IP does not match certificate's altnames` | You're connecting via a tunnel — set `DB_TLS_ALLOW_INVALID_HOSTNAMES=true`. |
| `Authentication failed` | Wrong username/password, or special characters in the password aren't URL-encoded. |

Other things to know:
- DocumentDB implements the MongoDB **3.6 / 4.0 / 5.0** APIs; this app only uses basic CRUD, `findOneAndUpdate`, and a simple index — all supported.
- `readPreference=secondaryPreferred` spreads reads to replicas. If you need strict read-after-write consistency, change it to `primary`.

---

## Deployment ideas (AWS)

- **Backend:** ECS Fargate (or EC2) in private subnets of the DocumentDB VPC, behind an Application Load Balancer. Health check path: `/health`.
- **Frontend:** `npm run build` → upload `dist/` to S3 + CloudFront, or use the nginx Docker image.
- **Secrets:** connection string in Secrets Manager, injected as an env var into the task.
- **Routing:** put the frontend and API under one CloudFront/ALB domain (`/api/*` → backend) so `VITE_API_URL` can stay empty and CORS isn't needed.
