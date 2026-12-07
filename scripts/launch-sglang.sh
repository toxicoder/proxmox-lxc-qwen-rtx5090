#!/usr/bin/env bash
# Launch SGLang serving RadixArk Qwen4-35B-A3B-NVFP4 (recommended for RTX 5090).
# Experts stay on GPU; PLE table is offloaded to host RAM.
# Run INSIDE the LXC after installing SGLang.
# Requires ~25 GiB free host RAM for the PLE table.
# Long context: ./launch-sglang.sh --long-context
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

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

MODEL="${MODEL:-/models/Qwen4-35B-A3B-NVFP4}"
PORT="${PORT:-8000}"
MEM_FRACTION="${MEM_FRACTION:-0.90}"
MAX_TOTAL_TOKENS="${MAX_TOTAL_TOKENS:-32768}"

if [[ "${LONG_CONTEXT}" -eq 1 ]]; then
  # Practical long context for Qwen4 NVFP4 + PLE offload on 32 GB
  MAX_TOTAL_TOKENS="${MAX_TOTAL_TOKENS:-131072}"
  MEM_FRACTION="${MEM_FRACTION:-0.95}"
  log "Long-context mode: 131k total tokens, mem-fraction 0.95"
fi

if [[ ! -d "${MODEL}" && ! -f "${MODEL}" ]]; then
  die "Model path does not exist: ${MODEL}\nRun: 05c-download-model.sh qwen4-35b-a3b-nvfp4"
fi

log "Starting SGLang (optimal for Qwen4 NVFP4 on RTX 5090)"
log "Model: ${MODEL}"
log "PLE offload enabled (~25 GiB host RAM required)"
log "Mem fraction: ${MEM_FRACTION}  Max total tokens: ${MAX_TOTAL_TOKENS}"

exec python -m sglang.launch_server \
  --model-path "${MODEL}" \
  --ple-offload-embedding \
  --mem-fraction-static "${MEM_FRACTION}" \
  --max-total-tokens "${MAX_TOTAL_TOKENS}" \
  --qsa-indexer-dtype fp8_e4m3 \
  --linear-attn-prefill-backend flashinfer \
  --linear-attn-decode-backend flashinfer \
  --trust-remote-code \
  --host 0.0.0.0 \
  --port "${PORT}" \
  --reasoning-parser qwen4 \
  --tool-call-parser qwen4
