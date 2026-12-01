#!/usr/bin/env bash
# Install vLLM inside the container. Idempotent.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/common.sh" 2>/dev/null || true

if ! declare -f log >/dev/null; then
  log() { echo "[INFO] $*"; }
  log_ok() { echo "[OK] $*"; }
  die() { echo "[ERROR] $*" >&2; exit 1; }
fi

if [[ $EUID -ne 0 ]]; then
  die "Run as root."
fi

VENV="/opt/vllm-venv"

log "Installing system packages..."
apt update
apt install -y python3 python3-pip python3-venv git

if [[ ! -d "${VENV}" ]]; then
  log "Creating virtualenv at ${VENV}..."
  python3 -m venv "${VENV}"
else
  log "Virtualenv already exists."
fi

# shellcheck disable=SC1091
source "${VENV}/bin/activate"

pip install --upgrade pip
pip install "vllm>=0.8.0"

log_ok "vLLM installed."
log "Activate with: source ${VENV}/bin/activate"
log "Then use scripts/launch-vllm.sh (copy it in if needed)."
