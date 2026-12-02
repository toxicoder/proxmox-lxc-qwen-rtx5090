#!/usr/bin/env bash
# Launch vLLM serving the NVIDIA Qwen3.8-27B-NVFP4 model.
# Run INSIDE the LXC.
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

if [[ -f /etc/pve/version ]] || command -v pveversion >/dev/null 2>&1; then
  die "This script must be run INSIDE the LXC, not on the Proxmox host."
fi

MODEL="${MODEL:-/models/Qwen3.8-27B-NVFP4}"
PORT="${PORT:-8000}"
VENV="${VENV:-/opt/vllm-venv}"
MAX_LEN="${MAX_LEN:-131072}"
GPU_UTIL="${GPU_UTIL:-0.90}"
MAX_NUM_SEQS="${MAX_NUM_SEQS:-32}"

if [[ ! -d "${VENV}" ]]; then
  die "Virtualenv not found at ${VENV}. Run 04-install-vllm.sh first."
fi

if [[ ! -d "${MODEL}" && ! -f "${MODEL}" ]]; then
  die "Model path does not exist: ${MODEL}\nRun the download script first."
fi

# shellcheck disable=SC1091
source "${VENV}/bin/activate"

# Force Triton attention backend so FlashInfer does not try to JIT with nvcc
export VLLM_ATTENTION_BACKEND=TRITON_ATTN
export VLLM_USE_FLASHINFER=0
export VLLM_USE_FLASHINFER_SAMPLER=0

log "Starting vLLM on 0.0.0.0:${PORT}"
log "Model: ${MODEL} (NVFP4)"
log "Max context: ${MAX_LEN}  GPU util: ${GPU_UTIL}  max-num-seqs: ${MAX_NUM_SEQS}"
log "Forcing attention backend: TRITON_ATTN (no CUDA toolkit required)"

exec vllm serve "${MODEL}" \
  --host 0.0.0.0 \
  --port "${PORT}" \
  --gpu-memory-utilization "${GPU_UTIL}" \
  --max-model-len "${MAX_LEN}" \
  --max-num-seqs "${MAX_NUM_SEQS}" \
  --kv-cache-dtype fp8 \
  --enable-chunked-prefill \
  --enable-prefix-caching \
  --reasoning-parser qwen3 \
  --enable-auto-tool-choice \
  --tool-call-parser qwen3_xml \
  --attention-backend TRITON_ATTN
