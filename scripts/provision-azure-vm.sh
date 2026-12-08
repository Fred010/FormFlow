#!/usr/bin/env bash
set -euo pipefail

RESOURCE_GROUP="formflow-rg"
VM_NAME="formflow-vm"
LOCATION="uksouth"
ADMIN_USER="azureuser"

# Ordered list of candidate sizes
CANDIDATE_SIZES=("Standard_D2s_v3" "Standard_D2as_v5" "Standard_B2ms" "Standard_B2s_v2" "Standard_B2ats_v2")

echo "=== 1. Ensuring Azure Resource Group: ${RESOURCE_GROUP} in ${LOCATION} ==="
az group create \
  --name "${RESOURCE_GROUP}" \
  --location "${LOCATION}" \
  --output none

VM_IP=""
for SIZE in "${CANDIDATE_SIZES[@]}"; do
  echo "=== 2. Attempting to provision ${VM_NAME} with size: ${SIZE} ==="
  if VM_IP=$(az vm create \
    --resource-group "${RESOURCE_GROUP}" \
    --name "${VM_NAME}" \
    --location "${LOCATION}" \
    --image Ubuntu2404 \
    --size "${SIZE}" \
    --admin-username "${ADMIN_USER}" \
    --generate-ssh-keys \
    --public-ip-sku Standard \
    --query publicIpAddress \
    --output tsv 2>/dev/null); then
    echo ">>> Success with VM size: ${SIZE}"
    break
  else
    echo ">>> Size ${SIZE} unavailable in ${LOCATION}, trying next candidate..."
  fi
done

if [ -z "${VM_IP}" ]; then
  echo "ERROR: None of the candidate sizes succeeded in ${LOCATION}. Check allowed regions via: az policy assignment list"
  exit 1
fi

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