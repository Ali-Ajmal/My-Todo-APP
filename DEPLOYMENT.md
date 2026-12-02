# CI/CD: GitHub Actions → AWS EC2 (Nginx + Docker)

## How it works

```
 push / PR ──► Backend tests ─┐
               Frontend tests ┴─► (main only) Build images ──► push to ghcr.io ──► Deploy to EC2
                                                                                     │
                                                         ssh: deploy.sh <commit-sha> ◄┘
                                                           1. pull + start new containers
                                                           2. GET http://localhost/health (via Nginx)
                                                           3. healthy?  yes → done
                                                                        no  → start previous version, fail the run
```

| File | Purpose |
|------|---------|
| `.github/workflows/ci-cd.yml` | The pipeline |
| `deploy/setup-ec2.sh` | One-time server setup (Docker, Compose, Nginx) |
| `deploy/deploy.sh` | Runs on the server: deploy, health check, rollback |
| `deploy/docker-compose.prod.yml` | Production containers (images from ghcr.io) |
| `deploy/nginx/todo-app.conf` | Host Nginx: `/api` + `/health` → backend, `/` → frontend |

Each release is a Docker image tagged with the git commit SHA. The server keeps the current and previous
images, so a rollback is just restarting the previous tag. It takes seconds and needs no rebuild.

---

## Step 1: Launch the EC2 instance

AWS Console → **EC2 → Launch instance**:

| Setting | Value |
|---------|-------|
| AMI | **Ubuntu Server 24.04 LTS** |
| Instance type | `t3.micro` or `t2.micro` (free tier is fine; images are built by GitHub, not on the server) |
| Key pair | Create one (RSA, `.pem`) and download it. You need it in Step 4. |
| Storage | 20 GB gp3 |
| Security group | Inbound **SSH 22** from `0.0.0.0/0` and **HTTP 80** from `0.0.0.0/0` |

> Port 22 must be open to the internet because GitHub-hosted runners use changing IPs. Login is
> key-only (Ubuntu disables password SSH by default), so keep the `.pem` private.

Then **EC2 → Elastic IPs → Allocate → Associate** it with the instance, so the IP doesn't change when
the instance restarts.

## Step 2: Prepare the server (once)

From your computer (Git Bash / PowerShell), in the project folder:

```bash
scp -i path/to/key.pem deploy/setup-ec2.sh ubuntu@<ELASTIC_IP>:~
ssh -i path/to/key.pem ubuntu@<ELASTIC_IP> "bash setup-ec2.sh"
```

> On Windows, if ssh complains the key permissions are "too open", run (PowerShell):
> `icacls path\to\key.pem /inheritance:r /grant:r "$($env:USERNAME):R"`

### Step 2b: HTTPS with a Let's Encrypt certificate for the IP (once)

```bash
scp -i path/to/key.pem deploy/setup-https.sh ubuntu@<ELASTIC_IP>:~
ssh -i path/to/key.pem ubuntu@<ELASTIC_IP> "bash setup-https.sh <ELASTIC_IP>"
```

This installs certbot, gets a certificate for the bare IP (Let's Encrypt's short-lived profile,
~6 days) and sets up automatic renewal (twice-daily timer, renews when 3 days are left, reloads Nginx).
Run it **before the first deploy**: the Nginx config in the repo serves HTTPS and needs the certificate.
Port 443 must be open in the security group, and port 80 too (renewals and the HTTP→HTTPS redirect).

## Step 3: Allow the server to reach MongoDB Atlas

Atlas → **Network Access → Add IP Address** → enter the Elastic IP.
(Without this, `/health` reports `db: down` and every deploy rolls back.)

> ⚠️ The Atlas password that used to be in `backend/.env.example` is in the git history.
> **Change it**: Atlas → Database Access → Edit user → Edit password. Use the new one below.

## Step 4: Add GitHub secrets

GitHub repo → **Settings → Secrets and variables → Actions → New repository secret**:

| Name | Value |
|------|-------|
| `EC2_HOST` | The Elastic IP, e.g. `3.110.25.40` |
| `EC2_USER` | `ubuntu` |
| `EC2_SSH_KEY` | The **whole** contents of the `.pem` file, including the `-----BEGIN…` / `-----END…` lines |
| `MONGODB_URI` | `mongodb+srv://<user>:<new-password>@<cluster-host>/?retryWrites=true&w=majority` |

`GITHUB_TOKEN` is provided automatically and is used to push and pull the images on ghcr.io.

## Step 5: Protect `main` (tests must pass before merging)

Settings → **Branches → Add branch ruleset** (or *branch protection rule*) for `main`:
- ✅ Require a pull request before merging
- ✅ Require status checks to pass → add **Backend tests** and **Frontend tests & build**

(The checks appear in the list after the workflow has run once.)

## Step 6: First deploy

Push this code to `main` (or merge a PR into it). Then watch **Actions** → *CI/CD*.
When it's green, open `https://<ELASTIC_IP>`; `https://<ELASTIC_IP>/health` shows the deployed commit:

```json
{"status":"ok","db":"up","version":"<commit sha>"}
```

Typical timing: tests ~1 min (in parallel) → images ~1–2 min (cached layers) → deploy ~30 s.

## Step 7: Prove the rollback works

1. On a new branch, add a bug the tests don't catch: make the server crash on startup in production.
   In `backend/src/server.js`, at the top of `start()`:
   ```js
   if (process.env.NODE_ENV === 'production') throw new Error('simulated broken release');
   ```
2. Open a PR. The tests pass (they don't run `server.js`), so merge it.
3. In the Actions log of the deploy step you'll see:
   ```
   Health check FAILED ...
   ROLLING BACK to <previous sha>
   Rollback to <previous sha> succeeded. Release <new sha> was NOT deployed.
   ```
   The run is marked ❌ and the site keeps serving the previous version.
4. Revert the change.

---

## Running tests locally

```bash
cd backend  && npm test   # API tests against an in-memory MongoDB (no setup needed)
cd frontend && npm test   # React component tests (Vitest + Testing Library)
```

## Useful commands on the server

```bash
cd /opt/todo-app
cat current_tag previous_tag                                   # what's deployed / rollback target
docker compose -f docker-compose.prod.yml ps
TAG=$(cat current_tag) docker compose -f docker-compose.prod.yml logs -f backend
```

Manual rollback (normally not needed):

```bash
echo <ghcr-token> | docker login ghcr.io -u <github-user> --password-stdin   # only if image isn't on the server
bash /opt/todo-app/deploy.sh $(cat /opt/todo-app/previous_tag) ghcr.io/<owner>/<repo>
```

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `Host key verification failed` / `Permission denied (publickey)` | Check `EC2_HOST`, `EC2_USER=ubuntu`, and that `EC2_SSH_KEY` is the full `.pem` contents. Port 22 must be open. |
| `permission denied ... docker.sock` | `setup-ec2.sh` added the user to the `docker` group; reboot the instance once. |
| Health check fails with `db: down` | Atlas IP access list (Step 3) or a wrong `MONGODB_URI` secret. Logs: see the deploy step output. |
| `denied` when pulling from ghcr.io | The workflow needs `packages: read`/`write` (already set). In repo Settings → Actions → General, keep "Read and write permissions" or the defaults. |
| Public health check fails but deploy step passed | Security group is missing inbound port 443, or the HTTPS certificate expired: `sudo certbot renew` on the server. |
