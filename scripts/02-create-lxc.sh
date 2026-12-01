#!/usr/bin/env bash
# Create (or update) an LXC with RTX 5090 device passthrough. Idempotent.
# Usage: bash scripts/02-create-lxc.sh <CTID> [STORAGE]
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

require_root

CTID="${1:?Usage: $0 <CTID> [STORAGE]}"
STORAGE="${2:-local-lvm}"
TEMPLATE_NAME="ubuntu-24.04-standard_24.04-2_amd64.tar.zst"
HOSTNAME="qwen-5090"

log "Configuring LXC ${CTID} (storage=${STORAGE})"

# Ensure template exists (Proxmox will refuse if missing)
if ! pveam list local | grep -q "${TEMPLATE_NAME}"; then
  log_warn "Template ${TEMPLATE_NAME} not found in local."
  log "Available templates:"
  pveam available | grep ubuntu-24.04 || true
  die "Please download a Ubuntu 24.04 template first: pveam download local ${TEMPLATE_NAME}"
fi

if pct status "${CTID}" >/dev/null 2>&1; then
  log "Container ${CTID} already exists. Updating configuration only."
else
  log "Creating new container ${CTID}..."
  pct create "${CTID}" "local:vztmpl/${TEMPLATE_NAME}" \
    --storage "${STORAGE}" \
    --hostname "${HOSTNAME}" \
    --cores 12 \
    --memory 49152 \
    --swap 0 \
    --rootfs "${STORAGE}:100" \
    --net0 name=eth0,bridge=vmbr0,ip=dhcp \
    --features nesting=1 \
    --unprivileged 1 \
    --ostype ubuntu \
    || die "pct create failed"
  log_ok "Container created."
fi

# Device passthrough (idempotent: pct set overwrites)
log "Setting GPU device passthrough..."
pct set "${CTID}" --dev0 path=/dev/nvidia0,mode=0666
pct set "${CTID}" --dev1 path=/dev/nvidiactl,mode=0666
pct set "${CTID}" --dev2 path=/dev/nvidia-uvm,mode=0666
pct set "${CTID}" --dev3 path=/dev/nvidia-uvm-tools,mode=0666
pct set "${CTID}" --dev4 path=/dev/nvidia-modeset,mode=0666

# Optional nvidia-caps
idx=5
if compgen -G "/dev/nvidia-caps/*" > /dev/null; then
  for cap in /dev/nvidia-caps/*; do
    pct set "${CTID}" --dev${idx} path="${cap}",mode=0666
    ((idx++))
  done
  log_ok "Added nvidia-caps devices."
fi

# Start if not running
STATUS=$(pct status "${CTID}" | awk '{print $2}')
if [[ "${STATUS}" != "running" ]]; then
  log "Starting container..."
  pct start "${CTID}" || die "Failed to start container"
else
  log "Container already running."
fi

log_ok "LXC ${CTID} is ready."
log "Enter with: pct enter ${CTID}"
log "Then run scripts/03-container-userspace.sh inside the container."
