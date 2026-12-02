#!/usr/bin/env bash
# Re-apply NVIDIA device passthrough to an existing LXC. Run on the Proxmox host.
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_ok()    { echo -e "\033[0;32m[OK]\033[0m $*"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

CTID="${1:-200}"
CONF="/etc/pve/lxc/${CTID}.conf"

[[ $EUID -eq 0 ]] || die "Run as root on the Proxmox host."

if ! pct status "${CTID}" >/dev/null 2>&1; then
  die "Container ${CTID} does not exist."
fi

log "Stopping container ${CTID}..."
pct stop "${CTID}" || true

log "Clearing old device mappings..."
for i in $(seq 0 15); do
  pct set "${CTID}" --delete "dev${i}" 2>/dev/null || true
done

log "Mapping current NVIDIA devices..."
idx=0
add_dev() {
  local path="$1"
  if [[ -e "${path}" ]]; then
    log "  ${path} -> dev${idx}"
    pct set "${CTID}" --dev${idx} path="${path}",mode=0666
    ((idx++))
  fi
}

add_dev /dev/nvidia0
add_dev /dev/nvidiactl
add_dev /dev/nvidia-uvm
add_dev /dev/nvidia-uvm-tools
add_dev /dev/nvidia-modeset

if compgen -G "/dev/nvidia-caps/*" > /dev/null; then
  for cap in /dev/nvidia-caps/*; do
    add_dev "${cap}"
  done
fi

log_ok "Mapped ${idx} device(s)."

# Ensure cgroup rules exist
if ! grep -q "lxc.cgroup2.devices.allow: c 195:" "${CONF}"; then
  log "Adding cgroup rules..."
  cat >> "${CONF}" << 'EOF'
lxc.cgroup2.devices.allow: c 195:* rwm
lxc.cgroup2.devices.allow: c 507:* rwm
lxc.cgroup2.devices.allow: c 510:* rwm
lxc.apparmor.profile: unconfined
EOF
fi

log "Starting container..."
pct start "${CTID}"

log_ok "Done. Enter with: pct enter ${CTID}"
log "Then run: nvidia-smi && ls -l /dev/nvidia*"
