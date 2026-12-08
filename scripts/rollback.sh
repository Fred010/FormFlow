#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: ./scripts/rollback.sh <TARGET_IMAGE_TAG> (e.g., v1.0.1-aff9a87)"
  exit 1
fi

TARGET_TAG="$1"
TARGET_SHA="${TARGET_TAG##*-}"
VM_HOST="20.127.54.124"
VM_USER="azureuser"

echo "=== Rolling back FormFlow production to ${TARGET_TAG} ==="
ssh "${VM_USER}@${VM_HOST}" "
  cd /opt/formflow && \
  sed -i 's/^IMAGE_TAG=.*/IMAGE_TAG=${TARGET_TAG}/' .env && \
  sed -i 's/^GIT_SHA=.*/GIT_SHA=${TARGET_SHA}/' .env && \
  docker compose up -d --no-build && \
  sleep 2 && \
  docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}' && \
  curl -fsS http://localhost/api/health
"
echo "=== Rollback to ${TARGET_TAG} verified! ==="
