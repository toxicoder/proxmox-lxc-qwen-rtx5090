#!/usr/bin/env bash
# Install vLLM inside the container. Idempotent.
# Fully safe under `set -u` even when piped to bash.
#
# Qwen4-35B-A3B requires a vLLM nightly (or the vllm/vllm-openai:qwen4 image).
# Stable 0.34/0.35 fall back to the generic Transformers backend, which
# does not support MTP on multimodal models and loses tok/s.
# Official recipe: min_vllm_version 0.36.0, nightly_required: true.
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

# Prefer the nightly that has native Qwen4MoeForConditionalGeneration + MTP.
# Falls back to the latest stable if the nightly index is unreachable.
log "Installing vLLM nightly (required for native Qwen4 MoE + MTP)..."
if ! pip install --pre --upgrade vllm --extra-index-url https://wheels.vllm.ai/nightly; then
  log_warn "Nightly install failed; falling back to latest stable (MTP may be unavailable)."
  pip install --upgrade "vllm>=0.35.0" || pip install --upgrade "vllm>=0.34.0"
fi

# Ensure transformers recognizes qwen4_moe.
log "Ensuring transformers recognizes qwen4_moe..."
pip install --upgrade "transformers>=5.0" || true

log_ok "vLLM installed."
log "Verify native Qwen4 support with: python -c \"import vllm; print(vllm.__version__)\""
log "Activate with: source ${VENV}/bin/activate"
log "Then use scripts/launch-vllm.sh."
