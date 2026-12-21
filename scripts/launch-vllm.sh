#!/usr/bin/env bash
# Launch vLLM serving a Qwen model (Qwen3.8-27B-NVFP4 or Qwen4-35B-A3B-NVFP4).
# Run INSIDE the LXC.
# Default: Qwen3.8-27B-NVFP4 at 262144 context length, max-num-seqs 8
# GPU memory utilization defaults to 1.0 so the extensible KV cache can use
# the full measured free memory. The old 0.95 default is ignored.
# Override with: GPU_UTIL=0.98 ./launch-vllm.sh
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

if [[ -f /etc/pve/version ]] || command -v pveversion >/dev/null 2>&1; then
  die "This script must be run INSIDE the LXC, not on the Proxmox host."
fi

# Parse flags
LONG_CONTEXT=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --long-context|-long-context)
      LONG_CONTEXT=1
      shift
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

MODEL="${MODEL:-/models/Qwen3.8-27B-NVFP4}"
PORT="${PORT:-8000}"
VENV="${VENV:-/opt/vllm-venv}"

# Intended defaults: 262,144 token context window
if [[ "${MODEL}" == *Qwen4* ]]; then
  MAX_LEN="${MAX_LEN:-262144}"
  MAX_NUM_SEQS="${MAX_NUM_SEQS:-4}"
  CONTEXT_NOTE="Qwen4 → 262k context, max-num-seqs 4"
else
  MAX_LEN="${MAX_LEN:-262144}"
  MAX_NUM_SEQS="${MAX_NUM_SEQS:-8}"
  CONTEXT_NOTE="Qwen3.8 → 262k context, max-num-seqs 8"
fi

# Force 1.0 by default so the 262k context fits.
# Ignore the old hardcoded 0.95 that was too low.
# Only honor GPU_UTIL if the user explicitly sets a different value.
EFFECTIVE_GPU_UTIL="1.0"
if [[ -n "${GPU_UTIL:-}" && "${GPU_UTIL}" != "0.95" ]]; then
  EFFECTIVE_GPU_UTIL="${GPU_UTIL}"
fi
CONTEXT_NOTE="${CONTEXT_NOTE}, GPU util ${EFFECTIVE_GPU_UTIL}"

if [[ "${LONG_CONTEXT}" -eq 1 ]]; then
  log "Long-context mode: ${CONTEXT_NOTE}"
else
  log "Using default settings: ${CONTEXT_NOTE}"
fi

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

# Detect model family for parsers and flags
REASONING_PARSER="qwen3"
TOOL_PARSER="qwen3_xml"
KV_CACHE_DTYPE="fp8"
EXTRA_FLAGS=()

if [[ "${MODEL}" == *Qwen4* ]]; then
  REASONING_PARSER="qwen4"
  TOOL_PARSER="qwen4"
  KV_CACHE_DTYPE="nvfp4"
  EXTRA_FLAGS+=(
    "--attention-config.indexer_kv_dtype" "fp8"
    "--speculative-config" '{"method":"mtp","num_speculative_tokens":3,"index_share_for_mtp_iteration":true}'
  )
  log "Detected Qwen4 model — using qwen4 parsers, NVFP4 KV cache, and MTP speculative decoding."
  log "Note: For maximum speed on RTX 5090 prefer SGLang (see launch-sglang.sh)."
else
  log "Using Qwen3-compatible parsers and FP8 KV cache."
fi

log "Starting vLLM on 0.0.0.0:${PORT}"
log "Model: ${MODEL}"
log "Max context: ${MAX_LEN}  max-num-seqs: ${MAX_NUM_SEQS}  GPU util: ${EFFECTIVE_GPU_UTIL}"
log "KV cache dtype: ${KV_CACHE_DTYPE}"

exec vllm serve "${MODEL}" \
  --host 0.0.0.0 \
  --port "${PORT}" \
  --gpu-memory-utilization "${EFFECTIVE_GPU_UTIL}" \
  --max-model-len "${MAX_LEN}" \
  --max-num-seqs "${MAX_NUM_SEQS}" \
  --kv-cache-dtype "${KV_CACHE_DTYPE}" \
  --enable-chunked-prefill \
  --enable-prefix-caching \
  --reasoning-parser "${REASONING_PARSER}" \
  --enable-auto-tool-choice \
  --tool-call-parser "${TOOL_PARSER}" \
  --attention-backend TRITON_ATTN \
  "${EXTRA_FLAGS[@]}"
