#!/usr/bin/env bash
# Runs ON the EC2 instance (called over SSH by GitHub Actions).
#
#   deploy.sh <tag> <image-prefix>
#
# 1. Installs/updates the Nginx site config if it changed.
# 2. Pulls and starts the new image tag.
# 3. Checks http://localhost/health (through Nginx) until it reports the new version.
# 4. If the check fails, starts the previous tag again and exits non-zero,
#    which marks the GitHub Actions run as failed.
set -euo pipefail

NEW_TAG="${1:?usage: deploy.sh <tag> <image-prefix>}"
export IMAGE_PREFIX="${2:?usage: deploy.sh <tag> <image-prefix>}"

APP_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$APP_DIR"

COMPOSE_FILE="$APP_DIR/docker-compose.prod.yml"
CURRENT_FILE="$APP_DIR/current_tag"
PREVIOUS_FILE="$APP_DIR/previous_tag"
# Checked over HTTPS through Nginx, the same path users take. -k is needed only because the
# certificate is issued for the public IP, not "localhost"; the workflow's public health check
# verifies the certificate itself.
BASE_URL="https://localhost"
HEALTH_URL="$BASE_URL/health"
HEALTH_RETRIES=30   # x 2s = 60s
HEALTH_DELAY=2

log() { echo "[deploy $(date -u +%H:%M:%S)] $*"; }

compose() { docker compose -f "$COMPOSE_FILE" "$@"; }

start_version() {
  local tag="$1"
  log "Starting version $tag"
  TAG="$tag" compose pull --quiet
  TAG="$tag" compose up -d --remove-orphans
}

health_check() {
  local tag="$1"
  log "Health check: waiting for $HEALTH_URL to report version $tag"
  for ((i = 1; i <= HEALTH_RETRIES; i++)); do
    local body
    body="$(curl -fsSk --max-time 3 "$HEALTH_URL" 2>/dev/null || true)"
    if [[ "$body" == *"\"status\":\"ok\""* && "$body" == *"\"version\":\"$tag\""* ]] \
       && curl -fsSk --max-time 3 "$BASE_URL/" 2>/dev/null | grep -q 'id="root"'; then
      log "Healthy after $i attempt(s): $body"
      return 0
    fi
    sleep "$HEALTH_DELAY"
  done
  log "Health check FAILED. Last response: ${body:-<none>}"
  return 1
}

install_nginx_config() {
  local src="$APP_DIR/nginx/todo-app.conf"
  local dest=/etc/nginx/sites-available/todo-app
  [[ -f "$src" ]] || return 0
  if sudo cmp -s "$src" "$dest" 2>/dev/null; then return 0; fi

  log "Updating Nginx config"
  local backup
  backup="$(mktemp)"
  sudo cp "$dest" "$backup" 2>/dev/null || true
  sudo cp "$src" "$dest"
  sudo ln -sf "$dest" /etc/nginx/sites-enabled/todo-app
  sudo rm -f /etc/nginx/sites-enabled/default
  if sudo nginx -t; then
    sudo systemctl reload nginx
  else
    log "New Nginx config is invalid, restoring the old one"
    [[ -s "$backup" ]] && sudo cp "$backup" "$dest"
    exit 1
  fi
}

# Deletes app images other than the current and previous ones, so the disk doesn't fill up.
cleanup_images() {
  local keep=("$NEW_TAG")
  [[ -n "$PREV_TAG" ]] && keep+=("$PREV_TAG")
  docker images --format '{{.Repository}}:{{.Tag}}' \
    | grep -E "^${IMAGE_PREFIX}/todo-(backend|frontend):" \
    | while read -r image; do
        local tag="${image##*:}"
        [[ " ${keep[*]} " == *" $tag "* ]] || docker rmi "$image" >/dev/null 2>&1 || true
      done || true
  docker image prune -f >/dev/null || true
}

PREV_TAG="$(cat "$CURRENT_FILE" 2>/dev/null || true)"
log "Deploying $NEW_TAG (currently running: ${PREV_TAG:-nothing})"

install_nginx_config
start_version "$NEW_TAG"

if health_check "$NEW_TAG"; then
  [[ -n "$PREV_TAG" && "$PREV_TAG" != "$NEW_TAG" ]] && echo "$PREV_TAG" > "$PREVIOUS_FILE"
  echo "$NEW_TAG" > "$CURRENT_FILE"
  cleanup_images
  log "Deploy of $NEW_TAG succeeded"
  exit 0
fi

log "Recent backend logs:"
TAG="$NEW_TAG" compose logs --tail=30 backend || true

if [[ -z "$PREV_TAG" || "$PREV_TAG" == "$NEW_TAG" ]]; then
  log "No previous version to roll back to"
  exit 1
fi

log "ROLLING BACK to $PREV_TAG"
start_version "$PREV_TAG"
if health_check "$PREV_TAG"; then
  log "Rollback to $PREV_TAG succeeded. Release $NEW_TAG was NOT deployed."
else
  log "Rollback to $PREV_TAG is ALSO unhealthy. Manual attention needed."
fi
exit 1
