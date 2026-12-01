#!/usr/bin/env bash
# Pull the pre-built LXC template from GHCR and place it in Proxmox template storage
# Usage: bash scripts/pull-template.sh [tag] [storage]
set -euo pipefail

TAG="${1:-latest}"
STORAGE="${2:-local}"
REPO="ghcr.io/toxicoder/proxmox-lxc-qwen-rtx5090"
TEMPLATE_NAME="proxmox-lxc-qwen-rtx5090.tar.zst"
DEST="/var/lib/vz/template/cache"

if ! command -v oras >/dev/null 2>&1; then
  echo "[ERROR] oras is required. Install it first:" >&2
  echo "  curl -LO https://github.com/oras-project/oras/releases/latest/download/oras_1.2.0_linux_amd64.tar.gz" >&2
  echo "  tar -xzf oras_1.2.0_linux_amd64.tar.gz -C /usr/local/bin oras" >&2
  exit 1
fi

echo "[INFO] Pulling ${REPO}:${TAG}..."
oras pull "${REPO}:${TAG}" -o .

if [[ ! -f "${TEMPLATE_NAME}" ]]; then
  echo "[ERROR] Expected template file not found after pull" >&2
  exit 1
fi

echo "[INFO] Moving template to Proxmox cache..."
sudo mkdir -p "${DEST}"
sudo mv "${TEMPLATE_NAME}" "${DEST}/"
sudo chown root:root "${DEST}/${TEMPLATE_NAME}"

echo "[OK] Template available at ${DEST}/${TEMPLATE_NAME}"
echo "Create a container with:"
echo "  pct create <CTID> local:vztmpl/${TEMPLATE_NAME} ..."
