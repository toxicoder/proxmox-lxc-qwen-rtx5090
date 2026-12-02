#!/usr/bin/env bash
# Install NVIDIA driver on the Proxmox host (idempotent, safe to re-run)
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

command_exists() {
  command -v "$1" >/dev/null 2>&1
}

# Optional: source common.sh only when we have a real script path
if [[ -n "${BASH_SOURCE[0]+x}" && -n "${BASH_SOURCE[0]}" ]]; then
  _script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [[ -f "${_script_dir}/lib/common.sh" ]]; then
    # shellcheck source=lib/common.sh
    source "${_script_dir}/lib/common.sh"
  fi
  unset _script_dir
fi

require_root

DRIVER_VERSION="${DRIVER_VERSION:-620.85.02}"
DRIVER_URL="https://us.download.nvidia.com/XFree86/Linux-x86_64/${DRIVER_VERSION}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"
INSTALL_DIR="/opt/nvidia"
RUNFILE="${INSTALL_DIR}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"

log "Starting host NVIDIA driver install (version ${DRIVER_VERSION})"
log "Running kernel: $(uname -r)"

if command_exists nvidia-smi; then
  CURRENT=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null | head -1 || true)
  if [[ "${CURRENT}" == "${DRIVER_VERSION}" ]]; then
    log_ok "Driver ${DRIVER_VERSION} already installed and active. Skipping."
    nvidia-smi
    exit 0
  else
    log_warn "Existing driver detected (${CURRENT}). Proceeding with reinstall of ${DRIVER_VERSION}."
  fi
fi

log "Installing build dependencies..."
apt update
apt install -y build-essential dkms "proxmox-headers-$(uname -r)" proxmox-default-headers wget

log "Configuring driver blacklist..."
BLACKLIST="/etc/modprobe.d/blacklist-gpu.conf"
cat > "${BLACKLIST}" <<'EOF'
blacklist nouveau
options nouveau modeset=0
blacklist nova
blacklist nova_core
options nova modeset=0
EOF
log_ok "Blacklist written to ${BLACKLIST}"

# Also write the nvidia-installer style file to be extra sure
mkdir -p /usr/lib/modprobe.d
cat > /usr/lib/modprobe.d/nvidia-installer-disable-nouveau.conf <<'EOF'
blacklist nouveau
options nouveau modeset=0
EOF

if lsmod | grep -qE '^(nouveau|nova)'; then
  log_warn "nouveau/nova is currently loaded."
  log "Rebuilding initramfs so the blacklist takes effect..."
  update-initramfs -u -k all || log_warn "update-initramfs returned non-zero"
  log_error "Nouveau is loaded. A reboot is required before the NVIDIA driver can be installed."
  log "Please reboot the host, then re-run the same bootstrap command:"
  log "  curl -fsSL \"https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/bootstrap.sh?\$(date +%s)\" | bash"
  exit 1
else
  log_ok "Conflicting modules not currently loaded."
fi

update-initramfs -u -k all || log_warn "update-initramfs returned non-zero (continuing)"

mkdir -p "${INSTALL_DIR}"
cd "${INSTALL_DIR}"

if [[ ! -f "${RUNFILE}" ]]; then
  log "Downloading driver..."
  wget -O "${RUNFILE}" "${DRIVER_URL}" || die "Failed to download driver from ${DRIVER_URL}"
  chmod +x "${RUNFILE}"
else
  log "Driver runfile already present, skipping download."
fi

log "Running NVIDIA installer (open kernel modules + DKMS)..."
"${RUNFILE}" \
  --dkms \
  --no-questions \
  --ui=none \
  --disable-nouveau \
  --kernel-module-type=open \
  || die "NVIDIA installer failed. Check /var/log/nvidia-installer.log"

if command_exists systemctl; then
  systemctl enable --now nvidia-persistenced || log_warn "Could not enable nvidia-persistenced (non-fatal)"
fi

log "Verification:"
if nvidia-smi; then
  log_ok "nvidia-smi succeeded."
else
  die "nvidia-smi failed after install."
fi

dkms status || true
ls -l /dev/nvidia* 2>/dev/null || log_warn "No /dev/nvidia* nodes visible yet (may appear after reboot)"

log_ok "Host driver installation finished."
