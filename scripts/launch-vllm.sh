#!/usr/bin/env bash
# Launch vLLM serving Qwen 27B NVFP4. Adjust MODEL path as needed.
set -euo pipefail

MODEL="${MODEL:-/models/Qwen3.8-27B-NVFP4}"
PORT="${PORT:-8000}"
VENV="${VENV:-/opt/vllm-venv}"

if [[ ! -d "${VENV}" ]]; then
  echo "[ERROR] Virtualenv not found at ${VENV}. Run 04-install-vllm.sh first." >&2
  exit 1
fi

if [[ ! -d "${MODEL}" && ! -f "${MODEL}" ]]; then
  echo "[ERROR] Model path does not exist: ${MODEL}" >&2
  echo "Set MODEL=/path/to/your/checkpoint" >&2
  exit 1
fi

# shellcheck disable=SC1091
source "${VENV}/bin/activate"

echo "[INFO] Starting vLLM on port ${PORT} with model ${MODEL}"

exec vllm serve "${MODEL}" \
  --quantization modelopt \
  --kv-cache-dtype fp8 \
  --speculative-config '{"method":"mtp","num_speculative_tokens":3}' \
  --gpu-memory-utilization 0.92 \
  --max-model-len 65536 \
  --enable-chunked-prefill \
  --enable-prefix-caching \
  --reasoning-parser qwen3 \
  --enable-auto-tool-choice \
  --tool-call-parser qwen3_xml \
  --port "${PORT}" \
  --host 0.0.0.0
