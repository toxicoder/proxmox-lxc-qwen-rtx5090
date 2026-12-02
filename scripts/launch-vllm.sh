#!/usr/bin/env bash
# Launch vLLM serving. Run INSIDE the LXC.
# Usage: MODEL=/models/Qwen3-27B bash launch-vllm.sh
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

if [[ -f /etc/pve/version ]] || command -v pveversion >/dev/null 2>&1; then
  die "This script must be run INSIDE the LXC, not on the Proxmox host."
fi

MODEL="${MODEL:-/models/Qwen3-27B}"
PORT="${PORT:-8000}"
VENV="${VENV:-/opt/vllm-venv}"
MAX_LEN="${MAX_LEN:-32768}"
GPU_UTIL="${GPU_UTIL:-0.92}"

if [[ ! -d "${VENV}" ]]; then
  die "Virtualenv not found at ${VENV}. Run 04-install-vllm.sh first."
fi

if [[ ! -d "${MODEL}" && ! -f "${MODEL}" ]]; then
  die "Model path does not exist: ${MODEL}\nRun 05-download-model.sh or set MODEL= to a valid path."
fi

# shellcheck disable=SC1091
source "${VENV}/bin/activate"

log "Starting vLLM on 0.0.0.0:${PORT}"
log "Model: ${MODEL}"
log "Max context: ${MAX_LEN}  GPU util: ${GPU_UTIL}"

exec vllm serve "${MODEL}" \
  --host 0.0.0.0 \
  --port "${PORT}" \
  --gpu-memory-utilization "${GPU_UTIL}" \
  --max-model-len "${MAX_LEN}" \
  --enable-chunked-prefill \
  --enable-prefix-caching \
  --reasoning-parser qwen3 \
  --enable-auto-tool-choice \
  --tool-call-parser qwen3_xml
