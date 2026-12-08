#!/usr/bin/env bash
set -euo pipefail

echo "=== 1. Installing Docker Engine & Docker Compose Plugin ==="
sudo apt-get update
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://docker.com -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://docker.com \
  $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

echo "=== 2. Configuring Docker Permissions & App Directory ==="
sudo usermod -aG docker "$USER"
sudo mkdir -p /opt/formflow/database
sudo chown -R "$USER":"$USER" /opt/formflow

echo "=========================================================="
echo "VM Host Setup Complete! Docker & /opt/formflow are ready."
echo "=========================================================="