#!/usr/bin/env bash
# Install vLLM inside the container. Idempotent.
# Fully safe under `set -u` even when piped to bash.
# Prefers vLLM >=0.35 for native Qwen4 MoE support (MTP + vision).
# Falls back to >=0.34 if needed. Also upgrades transformers for qwen4_moe.
set -euo pipefail

# Self-contained logging
log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_ok()    { echo -e "\033[0;32m[OK]\033[0m $*"; }
log_warn()  { echo -e "\033[1;33m[WARN]\033[0m $*" >&2; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

if [[ $EUID -ne 0 ]]; then
  die "Run as root."
fi

# Refuse to run on the Proxmox host
if [[ -f /etc/pve/version ]] || command -v pveversion >/dev/null 2>&1; then
  die "This script must be run INSIDE the LXC, not on the Proxmox host."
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

# Prefer a version with native Qwen4 MoE (MTP works). Fall back if unavailable.
if ! pip install "vllm>=0.35.0"; then
  log_warn "vLLM >=0.35 not available; falling back to >=0.34 (MTP disabled for Qwen4)."
  pip install "vllm>=0.34.0"
fi

# Qwen4 (qwen4_moe) needs a recent transformers. Upgrade after vLLM so we
# override any older pin that vLLM pulled.
log "Ensuring transformers recognizes qwen4_moe (Qwen4)..."
pip install --upgrade "transformers>=5.0" || pip install --upgrade git+https://github.com/huggingface/transformers.git

log_ok "vLLM installed."
log_ok "transformers upgraded for Qwen4 support."
log "Activate with: source ${VENV}/bin/activate"
log "Then use scripts/launch-vllm.sh (copy it in if needed)."
log "If you upgraded past 0.34, you can re-enable MTP with ENABLE_MTP=1."
