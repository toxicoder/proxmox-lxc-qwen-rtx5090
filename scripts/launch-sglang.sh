#!/usr/bin/env bash
# Launch SGLang serving RadixArk Qwen4-35B-A3B-NVFP4 (recommended secondary for RTX 5090 tok/s).
# Experts stay on GPU; PLE table is offloaded to host RAM.
# Run INSIDE the LXC after installing SGLang.
# Requires ~25 GiB free host RAM for the PLE table.
#
# Defaults optimized for decode speed (cc=1):
#   MTP/NEXTN-3, mem-fraction 0.93, max-total-tokens 65536, max-running-requests 2
# Long context (262k): ./launch-sglang.sh --long-context
# Vision: vision is supported by the checkpoint; add --mm-processor-kwargs if needed.
#
# Stops the vLLM service first so only one engine runs.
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
MEM_FRACTION="${MEM_FRACTION:-0.93}"
MAX_TOTAL_TOKENS="${MAX_TOTAL_TOKENS:-65536}"
MAX_RUNNING="${MAX_RUNNING:-2}"

if [[ "${LONG_CONTEXT}" -eq 1 ]]; then
  # Practical 262k for Qwen4 NVFP4 + PLE offload on 32 GB (vision still works with pixel caps)
  MAX_TOTAL_TOKENS="${MAX_TOTAL_TOKENS:-262144}"
  MEM_FRACTION="${MEM_FRACTION:-0.95}"
  MAX_RUNNING="${MAX_RUNNING:-1}"
  log "Long-context mode: 262k total tokens, mem-fraction ${MEM_FRACTION}, max-running ${MAX_RUNNING}"
fi

if [[ ! -d "${MODEL}" && ! -f "${MODEL}" ]]; then
  die "Model path does not exist: ${MODEL}\nRun: 05c-download-model.sh qwen4-35b-a3b-nvfp4"
fi

# Mutual exclusion: stop the vLLM service if it is running
if systemctl is-active --quiet qwen-vllm 2>/dev/null; then
  log "Stopping qwen-vllm.service so only one model runs..."
  systemctl stop qwen-vllm || true
fi

log "Starting SGLang (optimized for tok/s on RTX 5090)"
log "Model: ${MODEL}"
log "PLE offload enabled (~25 GiB host RAM required)"
log "Mem fraction: ${MEM_FRACTION}  Max total tokens: ${MAX_TOTAL_TOKENS}  Max running: ${MAX_RUNNING}"
log "Speculative: NEXTN MTP-3 (built-in, best general-purpose speed without extra download)"

exec python -m sglang.launch_server \
  --model-path "${MODEL}" \
  --ple-offload-embedding \
  --mem-fraction-static "${MEM_FRACTION}" \
  --max-total-tokens "${MAX_TOTAL_TOKENS}" \
  --max-running-requests "${MAX_RUNNING}" \
  --qsa-indexer-dtype fp8_e4m3 \
  --linear-attn-prefill-backend flashinfer \
  --linear-attn-decode-backend flashinfer \
  --speculative-algorithm NEXTN \
  --speculative-num-steps 3 \
  --speculative-eagle-topk 1 \
  --speculative-num-draft-tokens 4 \
  --trust-remote-code \
  --host 0.0.0.0 \
  --port "${PORT}" \
  --reasoning-parser qwen4 \
  --tool-call-parser qwen4
