#!/usr/bin/env bash
# Download a model into the container. Idempotent (skips if already present).
# Usage: ./05c-download-model.sh [qwen4-35b-a3b-nvfp4 | qwen3.8-27b-nvfp4 | qwen4-35b-a3b-gguf]
# Default: qwen4-35b-a3b-nvfp4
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

MODEL="${1:-qwen4-35b-a3b-nvfp4}"
VENV="${VENV:-/opt/vllm-venv}"
MODEL_DIR="${MODEL_DIR:-/models}"

case "${MODEL}" in
  qwen4-35b-a3b-nvfp4)
    MODEL_ID="RadixArk/Qwen4-35B-A3B-NVFP4"
    LOCAL_NAME="Qwen4-35B-A3B-NVFP4"
    log "Using RadixArk NVFP4 Qwen4-35B-A3B (default, optimal for RTX 5090)."
    log "Experts stay on GPU; PLE (n-gram) table is offloaded to host RAM (~25 GiB)."
    ;;
  qwen3.8-27b-nvfp4)
    MODEL_ID="nvidia/Qwen3.8-27B-NVFP4"
    LOCAL_NAME="Qwen3.8-27B-NVFP4"
    log "Using NVIDIA ModelOpt NVFP4 Qwen3.8-27B (~20-22GB, secondary option)."
    ;;
  qwen4-35b-a3b-gguf)
    MODEL_ID="unsloth/Qwen4-35B-A3B-GGUF"
    LOCAL_NAME="Qwen4-35B-A3B-UD-Q4_K_XL"
    QUANT="UD-Q4_K_XL"
    log "Using Unsloth Dynamic GGUF Qwen4-35B-A3B (${QUANT})."
    ;;
  *)
    die "Unknown model: ${MODEL}. Choose: qwen4-35b-a3b-nvfp4 | qwen3.8-27b-nvfp4 | qwen4-35b-a3b-gguf"
    ;;
esac

TARGET="${MODEL_DIR}/${LOCAL_NAME}"

# Skip if already downloaded (non-empty directory)
if [[ "${MODEL}" != "qwen4-35b-a3b-gguf" && -d "${TARGET}" && -n "$(ls -A "${TARGET}" 2>/dev/null || true)" ]]; then
  log_ok "Model already present at ${TARGET}. Skipping download."
  log "Launch with: MODEL=${TARGET} /opt/launch-vllm.sh"
  exit 0
fi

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

if [[ "${MODEL}" == "qwen4-35b-a3b-gguf" ]]; then
  log "Downloading ${MODEL_ID} (${QUANT}) → ${MODEL_DIR}"
  "${HF_CMD}" download "${MODEL_ID}" --include "*${QUANT}*.gguf" --local-dir "${MODEL_DIR}"
else
  log "Downloading ${MODEL_ID} → ${TARGET}"
  "${HF_CMD}" download "${MODEL_ID}" --local-dir "${TARGET}"
fi

log_ok "Model ready at ${TARGET}."
log "Launch with: MODEL=${TARGET} /opt/launch-vllm.sh"
