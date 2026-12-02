#!/usr/bin/env bash
# Install matching NVIDIA userspace inside the LXC. Idempotent.
# Fully safe under `set -u` even when piped to bash.
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_ok()    { echo -e "\033[0;32m[OK]\033[0m $*"; }
log_warn()  { echo -e "\033[1;33m[WARN]\033[0m $*" >&2; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

if [[ $EUID -ne 0 ]]; then
  die "Run as root inside the container."
fi

if [[ -f /etc/pve/version ]] || command -v pveversion >/dev/null 2>&1; then
  die "This script must be run INSIDE the LXC, not on the Proxmox host."
fi

DRIVER_VERSION="${DRIVER_VERSION:-620.85.02}"
DRIVER_URL="https://us.download.nvidia.com/XFree86/Linux-x86_64/${DRIVER_VERSION}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"
INSTALL_DIR="/opt/nvidia"
RUNFILE="${INSTALL_DIR}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"

log "Installing NVIDIA userspace ${DRIVER_VERSION} inside container"

# Quick check: if nvidia-smi already works and matches, skip
if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
  CURRENT=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null | head -1 || true)
  if [[ "${CURRENT}" == "${DRIVER_VERSION}" ]]; then
    log_ok "Userspace already matches ${DRIVER_VERSION} and nvidia-smi works. Skipping."
    nvidia-smi
    exit 0
  fi
fi

apt update
apt install -y wget

mkdir -p "${INSTALL_DIR}"
cd "${INSTALL_DIR}"

if [[ ! -f "${RUNFILE}" ]]; then
  log "Downloading driver runfile..."
  wget -O "${RUNFILE}" "${DRIVER_URL}" || die "Download failed"
  chmod +x "${RUNFILE}"
fi

log "Running installer with --no-kernel-module..."
"${RUNFILE}" \
  --no-kernel-module \
  --no-questions \
  --ui=none \
  --no-opengl-files \
  || die "Userspace installer failed"

log "Verification:"
if nvidia-smi; then
  log_ok "nvidia-smi works inside the container."
else
  log_warn "nvidia-smi failed."
  log "This is often fixed by restarting the container after device passthrough."
  log "From the host run: pct stop 200 && pct start 200"
  log "Then re-enter and re-run this script if needed."
  # Do not hard-fail here so the rest of a chained bootstrap can be diagnosed
fi

log_ok "Container userspace install finished."
