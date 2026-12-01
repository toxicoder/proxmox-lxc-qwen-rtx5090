#!/usr/bin/env bash
# Install matching NVIDIA userspace inside the LXC. Idempotent.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh" 2>/dev/null || true

# Fallback logging if lib not present (when script is copied alone)
if ! declare -f log >/dev/null; then
  log() { echo "[INFO] $*"; }
  log_ok() { echo "[OK] $*"; }
  log_warn() { echo "[WARN] $*" >&2; }
  log_error() { echo "[ERROR] $*" >&2; }
  die() { log_error "$*"; exit 1; }
fi

if [[ $EUID -ne 0 ]]; then
  die "Run as root inside the container."
fi

DRIVER_VERSION="${DRIVER_VERSION:-620.85.02}"
DRIVER_URL="https://us.download.nvidia.com/XFree86/Linux-x86_64/${DRIVER_VERSION}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"
INSTALL_DIR="/opt/nvidia"
RUNFILE="${INSTALL_DIR}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"

log "Installing NVIDIA userspace ${DRIVER_VERSION} inside container"

if command -v nvidia-smi >/dev/null 2>&1; then
  CURRENT=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null | head -1 || true)
  if [[ "${CURRENT}" == "${DRIVER_VERSION}" ]]; then
    log_ok "Userspace already matches ${DRIVER_VERSION}. Skipping."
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
  die "nvidia-smi failed. Check that host driver is loaded and devices are passed through."
fi

log_ok "Container userspace install complete."
