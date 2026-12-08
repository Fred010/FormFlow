#!/usr/bin/env bash
set -euo pipefail

echo "=== 1. Installing Docker Engine & Docker Compose Plugin ==="
sudo rm -f /etc/apt/sources.list.d/docker.list /etc/apt/keyrings/docker.asc
curl -fsSL https://docker.com | sudo sh

echo "=== 2. Configuring Docker Permissions & App Directory ==="
sudo usermod -aG docker "$USER"
sudo mkdir -p /opt/formflow/database
sudo chown -R "$USER":"$USER" /opt/formflow

echo "=========================================================="
echo "VM Host Setup Complete! Docker & /opt/formflow are ready."
echo "=========================================================="