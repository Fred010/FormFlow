#!/usr/bin/env bash
set -euo pipefail

DOCKERHUB_USER="fredbaafi101"
SHORT_SHA=$(git rev-parse --short HEAD)
VERSION_TAG="v1.0.0-${SHORT_SHA}"

echo "=========================================="
echo "Building and pushing release: ${VERSION_TAG}"
echo "=========================================="

# 1. Build and push Backend
docker build \
  -t ${DOCKERHUB_USER}/formflow-backend:${VERSION_TAG} \
  -t ${DOCKERHUB_USER}/formflow-backend:prod-current \
  ./backend

docker push ${DOCKERHUB_USER}/formflow-backend:${VERSION_TAG}
docker push ${DOCKERHUB_USER}/formflow-backend:prod-current

# 2. Build and push Frontend
docker build \
  --build-arg VITE_API_URL=/api \
  --build-arg VITE_APP_VERSION=${VERSION_TAG} \
  -t ${DOCKERHUB_USER}/formflow-frontend:${VERSION_TAG} \
  -t ${DOCKERHUB_USER}/formflow-frontend:prod-current \
  ./frontend

docker push ${DOCKERHUB_USER}/formflow-frontend:${VERSION_TAG}
docker push ${DOCKERHUB_USER}/formflow-frontend:prod-current

echo "=========================================="
echo "Successfully pushed ${VERSION_TAG} to Docker Hub!"
echo "=========================================="