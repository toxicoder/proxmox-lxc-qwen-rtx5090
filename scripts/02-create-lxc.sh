#!/usr/bin/env bash
# Create (or update) an LXC with RTX 5090 device passthrough. Idempotent.
# Fully safe under `set -u` even when piped to bash.
set -euo pipefail

# Self-contained logging
log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_ok()    { echo -e "\033[0;32m[OK]\033[0m $*"; }
log_warn()  { echo -e "\033[1;33m[WARN]\033[0m $*" >&2; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

require_root() {
  [[ $EUID -eq 0 ]] || die "This script must be run as root."
}

if [[ -n "${BASH_SOURCE[0]+x}" && -n "${BASH_SOURCE[0]}" ]]; then
  _script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [[ -f "${_script_dir}/lib/common.sh" ]]; then
    # shellcheck source=lib/common.sh
    source "${_script_dir}/lib/common.sh"
  fi
  unset _script_dir
fi

require_root

CTID="${1:?Usage: $0 <CTID> [STORAGE]}"
STORAGE="${2:-local-lvm}"
TEMPLATE_NAME="ubuntu-24.04-standard_24.04-2_amd64.tar.zst"
HOSTNAME="qwen-5090"

log "Configuring LXC ${CTID} (storage=${STORAGE})"

# Ensure template is downloaded
if ! pveam list local | grep -q "${TEMPLATE_NAME}"; then
  log "Template ${TEMPLATE_NAME} not present locally. Downloading now..."
  pveam update || log_warn "pveam update returned non-zero (continuing)"
  if pveam download local "${TEMPLATE_NAME}"; then
    log_ok "Template downloaded successfully."
  else
    die "Failed to download template. Try manually: pveam download local ${TEMPLATE_NAME}"
  fi
else
  log_ok "Template ${TEMPLATE_NAME} already present."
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

log "Setting GPU device passthrough..."
pct set "${CTID}" --dev0 path=/dev/nvidia0,mode=0666
pct set "${CTID}" --dev1 path=/dev/nvidiactl,mode=0666
pct set "${CTID}" --dev2 path=/dev/nvidia-uvm,mode=0666
pct set "${CTID}" --dev3 path=/dev/nvidia-uvm-tools,mode=0666
pct set "${CTID}" --dev4 path=/dev/nvidia-modeset,mode=0666

idx=5
if compgen -G "/dev/nvidia-caps/*" > /dev/null; then
  for cap in /dev/nvidia-caps/*; do
    pct set "${CTID}" --dev${idx} path="${cap}",mode=0666
    ((idx++))
  done
  log_ok "Added nvidia-caps devices."
fi

STATUS=$(pct status "${CTID}" | awk '{print $2}')
if [[ "${STATUS}" != "running" ]]; then
  log "Starting container..."
  pct start "${CTID}" || die "Failed to start container"
else
  log "Container already running."
fi

log_ok "LXC ${CTID} is ready."
log "Enter with: pct enter ${CTID}"
log "Then run the container scripts via curl."
