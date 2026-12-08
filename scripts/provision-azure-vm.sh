#!/usr/bin/env bash
set -euo pipefail

RESOURCE_GROUP="formflow-rg"
VM_NAME="formflow-vm"
LOCATION="uksouth"
VM_SIZE="Standard_B2s"
ADMIN_USER="azureuser"

echo "=== 1. Creating Azure Resource Group: ${RESOURCE_GROUP} in ${LOCATION} ==="
az group create \
  --name "${RESOURCE_GROUP}" \
  --location "${LOCATION}" \
  --output none

echo "=== 2. Provisioning Ubuntu 24.04 LTS VM: ${VM_NAME} ==="
VM_IP=$(az vm create \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${VM_NAME}" \
  --location "${LOCATION}" \
  --image Ubuntu2404 \
  --size "${VM_SIZE}" \
  --admin-username "${ADMIN_USER}" \
  --generate-ssh-keys \
  --public-ip-sku Standard \
  --query publicIpAddress \
  --output tsv)

echo "=== 3. Opening Port 80 (HTTP) on Network Security Group ==="
az vm open-port \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${VM_NAME}" \
  --port 80 \
  --priority 1001 \
  --output none

echo "=========================================================="
echo "Azure VM Provisioned Successfully!"
echo "Admin User : ${ADMIN_USER}"
echo "Public IP  : ${VM_IP}"
echo "SSH Command: ssh ${ADMIN_USER}@${VM_IP}"
echo "=========================================================="