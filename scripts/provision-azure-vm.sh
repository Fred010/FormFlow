#!/usr/bin/env bash
set -euo pipefail

RESOURCE_GROUP="formflow-rg"
VM_NAME="formflow-vm"
ADMIN_USER="azureuser"

CANDIDATE_REGIONS=("eastus" "eastus2" "francecentral" "swedencentral" "centralus")
CANDIDATE_SIZES=("Standard_D2s_v3" "Standard_B2ats_v2" "Standard_B2s_v2" "Standard_B2ms")

# Clean up any leftover empty resource group from previous attempts
az group delete --name "${RESOURCE_GROUP}" --yes >/dev/null 2>&1 || true

VM_IP=""
CHOSEN_REGION=""
CHOSEN_SIZE=""

for REGION in "${CANDIDATE_REGIONS[@]}"; do
  echo "=== Testing Azure Region: ${REGION} ==="
  az group create --name "${RESOURCE_GROUP}" --location "${REGION}" --output none

  for SIZE in "${CANDIDATE_SIZES[@]}"; do
    echo "  -> Trying size ${SIZE} in ${REGION}..."
    if VM_IP=$(az vm create \
      --resource-group "${RESOURCE_GROUP}" \
      --name "${VM_NAME}" \
      --location "${REGION}" \
      --image Ubuntu2404 \
      --size "${SIZE}" \
      --admin-username "${ADMIN_USER}" \
      --generate-ssh-keys \
      --public-ip-sku Standard \
      --query publicIpAddress \
      --output tsv 2>/dev/null); then
      CHOSEN_REGION="${REGION}"
      CHOSEN_SIZE="${SIZE}"
      break 2
    fi
  done

  # Delete resource group before trying next region
  az group delete --name "${RESOURCE_GROUP}" --yes >/dev/null 2>&1 || true
done

if [ -z "${VM_IP}" ]; then
  echo "ERROR: Could not provision a VM in any candidate region. Run one 'az vm create' without 2>/dev/null to see the exact subscription message."
  exit 1
fi

echo "=== Opening Port 80 (HTTP) on Network Security Group ==="
az vm open-port \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${VM_NAME}" \
  --port 80 \
  --priority 1001 \
  --output none

echo "=========================================================="
echo "Azure VM Provisioned Successfully!"
echo "Region     : ${CHOSEN_REGION}"
echo "VM Size    : ${CHOSEN_SIZE}"
echo "Admin User : ${ADMIN_USER}"
echo "Public IP  : ${VM_IP}"
echo "SSH Command: ssh ${ADMIN_USER}@${VM_IP}"
echo "=========================================================="