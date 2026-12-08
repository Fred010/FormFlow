#!/usr/bin/env bash
set -euo pipefail

echo "=== 1. Installing Docker Engine & Docker Compose v2 ==="
sudo rm -f /etc/apt/sources.list.d/docker.list /etc/apt/keyrings/docker.asc
sudo apt-get update
sudo apt-get install -y docker.io docker-compose-v2

echo "=== 2. Enabling Docker Service & Permissions ==="
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
sudo mkdir -p /opt/formflow/database
sudo chown -R "$USER":"$USER" /opt/formflow

echo "=========================================================="
echo "VM Host Setup Complete! Docker & /opt/formflow are ready."
echo "=========================================================="