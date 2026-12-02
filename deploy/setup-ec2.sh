#!/usr/bin/env bash
# One-time setup for a fresh Ubuntu 24.04 EC2 instance.
# Run it on the instance:   bash setup-ec2.sh
# Installs Docker, the Docker Compose plugin and Nginx, and creates /opt/todo-app.
set -euo pipefail

APP_DIR=/opt/todo-app

echo "==> Installing packages"
sudo apt-get update -y
sudo apt-get install -y docker.io docker-compose-v2 nginx curl

echo "==> Enabling services"
sudo systemctl enable --now docker nginx

echo "==> Letting $USER run docker without sudo"
sudo usermod -aG docker "$USER"

echo "==> Creating $APP_DIR"
sudo mkdir -p "$APP_DIR/nginx"
sudo chown -R "$USER:$USER" "$APP_DIR"

echo
echo "Done. Log out and back in (so the docker group applies), then check:"
echo "  docker compose version && nginx -v"
echo "Then push to main: GitHub Actions does the rest."
