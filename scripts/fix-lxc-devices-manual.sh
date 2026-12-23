#!/usr/bin/env bash
# Robust NVIDIA device passthrough using lxc.mount.entry with dynamic major detection.
# More reliable for NVML inside unprivileged LXC. Run on the Proxmox host.
# Fixes "Can't initialize NVML" / "Failed to infer device type" in vLLM.
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_ok()    { echo -e "\033[0;32m[OK]\033[0m $*"; }
log_warn()  { echo -e "\033[1;33m[WARN]\033[0m $*" >&2; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

CTID="${1:-200}"
CONF="/etc/pve/lxc/${CTID}.conf"

[[ $EUID -eq 0 ]] || die "Run as root on the Proxmox host."
[[ -f "${CONF}" ]] || die "Config ${CONF} not found."

# Collect unique major numbers using a regular array (safer under set -u)
majors=()
collect_majors() {
  local path major
  for path in /dev/nvidia* /dev/nvidia-caps/*; do
    [[ -e "${path}" ]] || continue
    major=$(stat -c '%t' "${path}" 2>/dev/null || true)
    if [[ -n "${major}" && "${major}" != "0" ]]; then
      major=$((16#${major}))
      # Add only if not already present
      local found=0
      for existing in "${majors[@]+${majors[@]}}"; do
        if [[ "$existing" == "$major" ]]; then
          found=1
          break
        fi
      done
      if [[ $found -eq 0 ]]; then
        majors+=("$major")
        log "  Found major ${major} for ${path}"
      fi
    fi
  done
}

log "Stopping container ${CTID}..."
pct stop "${CTID}" || true

# Remove old pct --dev lines (they can conflict with mount.entry)
sed -i '/^dev[0-9]*:/d' "${CONF}"

log "Detecting NVIDIA device majors..."
collect_majors

if [[ ${#majors[@]} -eq 0 ]]; then
  log_warn "No NVIDIA device nodes detected on host. Falling back to common majors only."
  log_warn "Confirm the driver is loaded: nvidia-smi && ls -l /dev/nvidia*"
else
  log "Writing cgroup2 allow rules for detected majors..."
  for major in "${majors[@]}"; do
    if ! grep -q "lxc.cgroup2.devices.allow: c ${major}:" "${CONF}"; then
      echo "lxc.cgroup2.devices.allow: c ${major}:* rwm" >> "${CONF}"
      log "  added allow for major ${major}"
    fi
  done
fi

if ! grep -q "lxc.apparmor.profile: unconfined" "${CONF}"; then
  echo "lxc.apparmor.profile: unconfined" >> "${CONF}"
fi

# Always ensure common ones as fallback
for fallback in 195 507 510 234 226; do
  if ! grep -q "lxc.cgroup2.devices.allow: c ${fallback}:" "${CONF}"; then
    echo "lxc.cgroup2.devices.allow: c ${fallback}:* rwm" >> "${CONF}"
  fi
done

log "Writing mount.entry lines (with mode=0666 for unprivileged)..."

add_mount() {
  local host_path="$1"
  local cont_path="$2"
  if [[ -e "${host_path}" ]]; then
    # Remove any old matching entry first
    sed -i "\|lxc.mount.entry: ${host_path} |d" "${CONF}"
    echo "lxc.mount.entry: ${host_path} ${cont_path} none bind,optional,create=file,mode=0666" >> "${CONF}"
    log "  mounted ${host_path} -> ${cont_path}"
  else
    log_warn "  skipped ${host_path} (missing on host)"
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

# Deduplicate conf (safe)
sort -u "${CONF}" -o "${CONF}.tmp" && mv "${CONF}.tmp" "${CONF}"

log "Starting container..."
pct start "${CTID}"

log_ok "Passthrough updated with dynamic majors and mode=0666 mounts."
log "Enter and verify:"
log "  pct enter ${CTID}"
log "  nvidia-smi"
log "  ls -l /dev/nvidia*"
log ""
log "If nvidia-smi still fails, check host: nvidia-smi && ls -l /dev/nvidia*"
log "Then re-run this script."
