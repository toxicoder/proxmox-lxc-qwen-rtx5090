#!/usr/bin/env bash
# Robust NVIDIA device passthrough using lxc.mount.entry (more reliable than pct --dev).
# Run on the Proxmox host.
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_ok()    { echo -e "\033[0;32m[OK]\033[0m $*"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

CTID="${1:-200}"
CONF="/etc/pve/lxc/${CTID}.conf"

[[ $EUID -eq 0 ]] || die "Run as root on the Proxmox host."
[[ -f "${CONF}" ]] || die "Config ${CONF} not found."

log "Stopping container ${CTID}..."
pct stop "${CTID}" || true

# Remove any existing pct --dev lines (they conflict)
sed -i '/^dev[0-9]*:/d' "${CONF}"

log "Writing cgroup + mount entries..."

# Ensure cgroup allows (major numbers from host: 195, 507, 510)
grep -q "lxc.cgroup2.devices.allow: c 195:" "${CONF}" || echo "lxc.cgroup2.devices.allow: c 195:* rwm" >> "${CONF}"
grep -q "lxc.cgroup2.devices.allow: c 507:" "${CONF}" || echo "lxc.cgroup2.devices.allow: c 507:* rwm" >> "${CONF}"
grep -q "lxc.cgroup2.devices.allow: c 510:" "${CONF}" || echo "lxc.cgroup2.devices.allow: c 510:* rwm" >> "${CONF}"
grep -q "lxc.apparmor.profile: unconfined" "${CONF}" || echo "lxc.apparmor.profile: unconfined" >> "${CONF}"

# Mount every existing NVIDIA node
add_mount() {
  local host_path="$1"
  local cont_path="$2"
  if [[ -e "${host_path}" ]]; then
    if ! grep -q "lxc.mount.entry: ${host_path} ${cont_path}" "${CONF}"; then
      echo "lxc.mount.entry: ${host_path} ${cont_path} none bind,optional,create=file" >> "${CONF}"
      log "  mounted ${host_path}"
    fi
  else
    log "  skipped ${host_path} (missing on host)"
  fi
}

add_mount /dev/nvidia0          dev/nvidia0
add_mount /dev/nvidiactl        dev/nvidiactl
add_mount /dev/nvidia-uvm       dev/nvidia-uvm
add_mount /dev/nvidia-uvm-tools dev/nvidia-uvm-tools
add_mount /dev/nvidia-modeset   dev/nvidia-modeset

if [[ -d /dev/nvidia-caps ]]; then
  for cap in /dev/nvidia-caps/*; do
    [[ -e "${cap}" ]] || continue
    name=$(basename "${cap}")
    add_mount "${cap}" "dev/nvidia-caps/${name}"
  done
fi

log_ok "Config updated."
log "Starting container..."
pct start "${CTID}"

log_ok "Done."
log "Enter and test: pct enter ${CTID}"
log "  nvidia-smi"
log "  ls -l /dev/nvidia*"
