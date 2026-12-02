#!/usr/bin/env bash
# Download a Qwen 27B NVFP4 (or compatible) model into the container.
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
MODEL_ID="${MODEL_ID:-Qwen/Qwen3-27B-Instruct}"   # Override with a quantized HF repo if desired
LOCAL_NAME="${LOCAL_NAME:-Qwen3-27B}"

if [[ ! -d "${VENV}" ]]; then
  die "Virtualenv not found at ${VENV}. Run 04-install-vllm.sh first."
fi

log "Activating venv and installing huggingface_hub..."
# shellcheck disable=SC1091
source "${VENV}/bin/activate"
pip install -q huggingface_hub

mkdir -p "${MODEL_DIR}"

log "Downloading model ${MODEL_ID} to ${MODEL_DIR}/${LOCAL_NAME}..."
huggingface-cli download "${MODEL_ID}" \
  --local-dir "${MODEL_DIR}/${LOCAL_NAME}" \
  --local-dir-use-symlinks False

log_ok "Model downloaded to ${MODEL_DIR}/${LOCAL_NAME}"
log "Set MODEL=${MODEL_DIR}/${LOCAL_NAME} when launching vLLM."
