#!/usr/bin/env bash
# Create and configure an Ubuntu 24.04 LXC with RTX 5090 device passthrough
# Usage: bash scripts/02-create-lxc.sh <CTID> <STORAGE>
set -euo pipefail

CTID="${1:?CTID required}"
STORAGE="${2:-local-lvm}"
TEMPLATE="ubuntu-24.04-standard_24.04-2_amd64.tar.zst"  # adjust if your template name differs

echo "=== Creating LXC ${CTID} on storage ${STORAGE} ==="

# Download template if missing (Proxmox will use its own if already present)
pct create "${CTID}" "local:vztmpl/${TEMPLATE}" \
  --storage "${STORAGE}" \
  --hostname qwen-5090 \
  --cores 12 \
  --memory 49152 \
  --swap 0 \
  --rootfs "${STORAGE}:100" \
  --net0 name=eth0,bridge=vmbr0,ip=dhcp \
  --features nesting=1 \
  --unprivileged 1 \
  --ostype ubuntu \
  || echo "Container may already exist; continuing to configure..."

# Device passthrough (mode 0666 works for both privileged and unprivileged)
pct set "${CTID}" --dev0 path=/dev/nvidia0,mode=0666
pct set "${CTID}" --dev1 path=/dev/nvidiactl,mode=0666
pct set "${CTID}" --dev2 path=/dev/nvidia-uvm,mode=0666
pct set "${CTID}" --dev3 path=/dev/nvidia-uvm-tools,mode=0666
pct set "${CTID}" --dev4 path=/dev/nvidia-modeset,mode=0666

# Optional: add nvidia-caps if present on host
if ls /dev/nvidia-caps/* >/dev/null 2>&1; then
  i=5
  for cap in /dev/nvidia-caps/*; do
    pct set "${CTID}" --dev${i} path="${cap}",mode=0666
    ((i++))
  done
fi

echo "=== Starting container ==="
pct start "${CTID}"

echo "LXC ${CTID} created and started."
echo "Enter it with: pct enter ${CTID}"
echo "Then run scripts/03-container-userspace.sh inside."
