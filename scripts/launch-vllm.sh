#!/usr/bin/env bash
# Launch vLLM serving a Qwen model (Qwen4-35B-A3B-NVFP4 default or Qwen3.8-27B-NVFP4 secondary).
# Run INSIDE the LXC.
#
# Qwen4-35B-A3B-NVFP4 defaults (primary, optimal on RTX 5090):
#   max-model-len 262144, vision enabled (4 MP pixel cap), NVFP4 KV, MTP-3,
#   max-num-seqs 2 (tok/s tuned), max-num-batched-tokens 4096, GPU util 1.0.
#   Requires ~25 GiB free host RAM for PLE offload.
#   Requires vLLM nightly (or vllm/vllm-openai:qwen4 image) for native
#   Qwen4MoeForConditionalGeneration + MTP. Stable 0.34 falls back to the
#   Transformers backend and cannot do MTP on multimodal models.
#
# Qwen3.8-27B-NVFP4 (optional secondary):
#   max-model-len 262144, max-num-seqs 4, GPU util 1.0, multimodal disabled,
#   max-num-batched-tokens 4096, FP8 KV, expandable segments.
#
# Overrides:
#   ENABLE_MM=0 ./launch-vllm.sh          # force text-only on Qwen4
#   ENABLE_MTP=0 ./launch-vllm.sh         # disable MTP (debug / older vLLM)
#   GPU_UTIL=0.98 ./launch-vllm.sh
#   MAX_NUM_SEQS=1 ./launch-vllm.sh       # single-stream max speed
#   MAX_NUM_BATCHED_TOKENS=8192 ./launch-vllm.sh  # higher prefill throughput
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

MODEL="${MODEL:-/models/Qwen4-35B-A3B-NVFP4}"
PORT="${PORT:-8000}"
VENV="${VENV:-/opt/vllm-venv}"
ENABLE_MM="${ENABLE_MM:-1}"
ENABLE_MTP="${ENABLE_MTP:-1}"

# Prefer 1.0 so vLLM extensible KV cache measures after warmup.
EFFECTIVE_GPU_UTIL="${GPU_UTIL:-1.0}"

# Model-specific defaults
if [[ "${MODEL}" == *Qwen3.8* || "${MODEL}" == *Qwen3* ]]; then
  # Secondary Qwen3.8
  MAX_LEN="${MAX_LEN:-262144}"
  MAX_NUM_SEQS="${MAX_NUM_SEQS:-4}"
  MAX_NUM_BATCHED_TOKENS="${MAX_NUM_BATCHED_TOKENS:-4096}"
  ENABLE_MM=0
  CONTEXT_NOTE="Qwen3.8 → 262k context, max-num-seqs 4 (text-only)"
else
  # Primary Qwen4
  MAX_LEN="${MAX_LEN:-262144}"
  MAX_NUM_SEQS="${MAX_NUM_SEQS:-2}"
  MAX_NUM_BATCHED_TOKENS="${MAX_NUM_BATCHED_TOKENS:-4096}"
  ENABLE_MM=1
  CONTEXT_NOTE="Qwen4 → 262k context, vision enabled, max-num-seqs 2 (tok/s tuned)"
fi

MM_FLAGS=()
if [[ "${ENABLE_MM}" == "1" ]]; then
  if [[ "${MODEL}" == *Qwen4* ]]; then
    # Cap images at ~4 MP so the vision encoder does not eat the 262k budget.
    MM_FLAGS=(
      --mm-processor-kwargs '{"size": {"longest_edge": 4194304, "shortest_edge": 65536}}'
    )
    CONTEXT_NOTE="${CONTEXT_NOTE}, vision on (4 MP cap)"
  else
    CONTEXT_NOTE="${CONTEXT_NOTE}, multimodal enabled"
  fi
else
  MM_FLAGS=(
    --limit-mm-per-prompt '{"image": 0, "video": 0}'
    --mm-processor-cache-gb 0
  )
  CONTEXT_NOTE="${CONTEXT_NOTE}, multimodal disabled (text-only)"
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

# Early NVML / GPU visibility check — fails fast with clear instructions
if ! command -v nvidia-smi >/dev/null 2>&1 || ! nvidia-smi >/dev/null 2>&1; then
  die "nvidia-smi failed (Can't initialize NVML). GPU is not visible inside the container.\n\nFix on the Proxmox host:\n  curl -fsSL https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/fix-lxc-devices-manual.sh | bash -s -- 200\n\nThen re-enter and confirm 'nvidia-smi' works before restarting the service."
fi
log_ok "nvidia-smi succeeded — GPU is visible."

# Mutual exclusion: stop any SGLang server on the same port
if pgrep -f "sglang.launch_server" >/dev/null 2>&1; then
  log "Stopping existing SGLang process so only one model runs..."
  pkill -f "sglang.launch_server" || true
  sleep 2
fi

# shellcheck disable=SC1091
source "${VENV}/bin/activate"

# Force Triton attention backend so FlashInfer does not try to JIT with nvcc
export VLLM_ATTENTION_BACKEND=TRITON_ATTN
export VLLM_USE_FLASHINFER=0
export VLLM_USE_FLASHINFER_SAMPLER=0
export PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True

# Detect model family for parsers and flags
# Prefer native qwen4 parsers when available (nightly); fall back to qwen3_xml.
REASONING_PARSER="qwen4"
TOOL_PARSER="qwen4"
KV_CACHE_DTYPE="fp8"
EXTRA_FLAGS=()

if [[ "${MODEL}" == *Qwen4* ]]; then
  KV_CACHE_DTYPE="nvfp4"
  EXTRA_FLAGS+=(
    --trust-remote-code
    --disable-flashinfer-autotune
    "--attention-config.indexer_kv_dtype" "fp8"
  )
  if [[ "${ENABLE_MTP}" == "1" ]]; then
    EXTRA_FLAGS+=(
      "--speculative-config" '{"method":"mtp","num_speculative_tokens":3,"index_share_for_mtp_iteration":true}'
    )
    log "Detected Qwen4 model — using qwen4 parsers, NVFP4 KV, MTP-3, and vision (4 MP cap)."
  else
    log "Detected Qwen4 model — using qwen4 parsers, NVFP4 KV, and vision (4 MP cap). MTP disabled."
  fi
  log "PLE table is offloaded to host RAM (~25 GiB required)."
  log "Note: Requires vLLM nightly for native Qwen4MoeForConditionalGeneration."
else
  REASONING_PARSER="qwen3"
  TOOL_PARSER="qwen3_xml"
  log "Using Qwen3-compatible parsers and FP8 KV cache (calibrated on this checkpoint)."
fi

log "Starting vLLM on 0.0.0.0:${PORT}"
log "Model: ${MODEL}"
log "Max context: ${MAX_LEN}  max-num-seqs: ${MAX_NUM_SEQS}  batched-tokens: ${MAX_NUM_BATCHED_TOKENS}  GPU util: ${EFFECTIVE_GPU_UTIL}"
log "KV cache dtype: ${KV_CACHE_DTYPE}"
log "Parsers: reasoning=${REASONING_PARSER} tool=${TOOL_PARSER}"

# Build and log the exact command so we can verify what is actually passed
CMD=(
  vllm serve "${MODEL}"
  --host 0.0.0.0
  --port "${PORT}"
  --gpu-memory-utilization "${EFFECTIVE_GPU_UTIL}"
  --max-model-len "${MAX_LEN}"
  --max-num-seqs "${MAX_NUM_SEQS}"
  --max-num-batched-tokens "${MAX_NUM_BATCHED_TOKENS}"
  --kv-cache-dtype "${KV_CACHE_DTYPE}"
  --enable-chunked-prefill
  --enable-prefix-caching
  --reasoning-parser "${REASONING_PARSER}"
  --enable-auto-tool-choice
  --tool-call-parser "${TOOL_PARSER}"
  --attention-backend TRITON_ATTN
  "${MM_FLAGS[@]}"
  "${EXTRA_FLAGS[@]}"
)

log "Command: ${CMD[*]}"
exec "${CMD[@]}"
