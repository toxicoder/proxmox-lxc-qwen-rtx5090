#!/usr/bin/env bash
# Download the optimal Qwen 27B NVFP4 model for RTX 5090.
# Fresh filename to bypass GitHub raw CDN cache.
# Fully safe under set -u. Run INSIDE the LXC.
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

VENV="${VENV:-/opt/vllm-venv}"
MODEL_DIR="${MODEL_DIR:-/models}"
# Official NVIDIA ModelOpt NVFP4 of Qwen3.8-27B — best quality/speed fit for 32GB RTX 5090
MODEL_ID="${MODEL_ID:-nvidia/Qwen3.8-27B-NVFP4}"
LOCAL_NAME="${LOCAL_NAME:-Qwen3.8-27B-NVFP4}"

if [[ ! -d "${VENV}" ]]; then
  die "Virtualenv not found at ${VENV}. Run 04-install-vllm.sh first."
fi

log "Activating venv and ensuring huggingface_hub is current..."
# shellcheck disable=SC1091
source "${VENV}/bin/activate"
pip install -q --upgrade huggingface_hub

HF_CMD=""
if [[ -x "${VENV}/bin/hf" ]]; then
  HF_CMD="${VENV}/bin/hf"
elif command -v hf >/dev/null 2>&1; then
  HF_CMD="hf"
elif [[ -x "${VENV}/bin/huggingface-cli" ]]; then
  HF_CMD="${VENV}/bin/huggingface-cli"
elif command -v huggingface-cli >/dev/null 2>&1; then
  HF_CMD="huggingface-cli"
else
  die "No Hugging Face CLI found (tried hf and huggingface-cli)."
fi

mkdir -p "${MODEL_DIR}"

log "Downloading optimal model ${MODEL_ID} → ${MODEL_DIR}/${LOCAL_NAME}"
log "(NVIDIA ModelOpt NVFP4, ~20-22GB, designed for Blackwell / RTX 5090)"
"${HF_CMD}" download "${MODEL_ID}" --local-dir "${MODEL_DIR}/${LOCAL_NAME}"

log_ok "Model ready at ${MODEL_DIR}/${LOCAL_NAME}"
log "Launch with: MODEL=${MODEL_DIR}/${LOCAL_NAME} /opt/launch-vllm.sh"
