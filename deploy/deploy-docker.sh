#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
COMPOSE_FILE="$SCRIPT_DIR/docker-compose.prod.yml"

cd "$APP_DIR"

if [ ! -f "$APP_DIR/.env" ]; then
  echo "ERROR: $APP_DIR/.env not found. Upload it via scp before deploying."
  exit 1
fi

echo "Pulling backend image..."
if ! docker compose -f "$COMPOSE_FILE" pull; then
  if [ -n "${GITHUB_TOKEN:-}" ] && [ -n "${GHCR_USER:-}" ]; then
    echo "$GITHUB_TOKEN" | docker login ghcr.io -u "$GHCR_USER" --password-stdin
    docker compose -f "$COMPOSE_FILE" pull
  else
    exit 1
  fi
fi

# Stop legacy PM2 process if present so port 7010/5000 never conflicts
if command -v pm2 >/dev/null 2>&1; then
  pm2 delete dhansource-api 2>/dev/null || true
  pm2 delete fin_backend 2>/dev/null || true
  pm2 save 2>/dev/null || true
fi

echo "Starting dhansource-api container..."
docker compose -f "$COMPOSE_FILE" up -d --remove-orphans

echo "Pruning unused images to keep 30 GB EBS disk clean..."
docker image prune -f

echo "Health check:"
sleep 3
curl -fsS http://127.0.0.1:7010/health || true
echo ""
