#!/usr/bin/env bash
# Zero-dependency bootstrap for Proxmox host.
# Requires only: curl, bash (standard on Proxmox).
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/bootstrap.sh | bash
# Or with arguments:
#   curl -fsSL .../bootstrap.sh | bash -s -- 200 local-zfs
set -euo pipefail

CACHEBUST="$(date +%s)-$RANDOM"
REPO_RAW="https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main"
CTID="${1:-200}"
STORAGE="${2:-local-lvm}"
WORKDIR="$(mktemp -d /tmp/pve-qwen-bootstrap.XXXXXX)"

cleanup() {
  rm -rf "${WORKDIR}"
}
trap cleanup EXIT

echo "[INFO] Proxmox LXC + RTX 5090 bootstrap (cachebust=${CACHEBUST})"
echo "[INFO] CTID=${CTID} STORAGE=${STORAGE}"
echo "[INFO] Working directory: ${WORKDIR}"

if ! command -v curl >/dev/null 2>&1; then
  echo "[ERROR] curl is required." >&2
  exit 1
fi

if [[ $EUID -ne 0 ]]; then
  echo "[ERROR] Must run as root." >&2
  exit 1
fi

fetch() {
  local path="$1"
  local dest="${WORKDIR}/${path}"
  mkdir -p "$(dirname "${dest}")"
  echo "[INFO] Fetching ${path}..."
  curl -fsSL -H "Cache-Control: no-cache" -H "Pragma: no-cache" \
    "${REPO_RAW}/${path}?cb=${CACHEBUST}" -o "${dest}"
  chmod +x "${dest}" 2>/dev/null || true
}

# Download everything needed so relative sources work
fetch scripts/lib/common.sh
fetch scripts/01-host-driver.sh
fetch scripts/02-create-lxc.sh

echo "[INFO] Step 1/2: Installing host NVIDIA driver..."
bash "${WORKDIR}/scripts/01-host-driver.sh"

echo "[INFO] Step 2/2: Creating LXC with GPU passthrough..."
bash "${WORKDIR}/scripts/02-create-lxc.sh" "${CTID}" "${STORAGE}"

echo
echo "[OK] Bootstrap complete."
echo "Next steps:"
echo "  pct enter ${CTID}"
echo "  curl -fsSL ${REPO_RAW}/scripts/03-container-userspace.sh | bash"
echo "  curl -fsSL ${REPO_RAW}/scripts/04-install-vllm.sh | bash"
