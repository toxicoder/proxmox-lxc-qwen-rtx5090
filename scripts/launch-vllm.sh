#!/usr/bin/env bash
# Example launch for Qwen 27B NVFP4 on a single RTX 5090
# Adjust model path and flags to a validated recipe for your exact checkpoint
set -euo pipefail

MODEL="${MODEL:-/models/Qwen3.8-27B-NVFP4}"
PORT="${PORT:-8000}"

source /opt/vllm-venv/bin/activate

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
