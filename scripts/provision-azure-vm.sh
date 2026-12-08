#!/usr/bin/env bash
set -euo pipefail

RESOURCE_GROUP="formflow-rg"
VM_NAME="formflow-vm"
ADMIN_USER="azureuser"

CANDIDATE_REGIONS=("eastus")
CANDIDATE_SIZES=("Standard_D2s_v4" "Standard_D2as_v4" "Standard_D2s_v7" "Standard_D2as_v7")

# Clean up any leftover empty resource groups from earlier tests
az group delete --name "${RESOURCE_GROUP}" --yes >/dev/null 2>&1 || true
az group delete --name "formflow-test" --yes --no-wait >/dev/null 2>&1 || true

VM_IP=""
CHOSEN_REGION=""
CHOSEN_SIZE=""

for REGION in "${CANDIDATE_REGIONS[@]}"; do
  echo "=== Creating Azure Resource Group: ${RESOURCE_GROUP} in ${REGION} ==="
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
done

if [ -z "${VM_IP}" ]; then
  echo "ERROR: Could not provision VM. Run without 2>/dev/null to inspect."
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