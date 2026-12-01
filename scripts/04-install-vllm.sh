#!/usr/bin/env bash
# Run INSIDE the LXC after userspace driver is working
set -euo pipefail

echo "=== Installing Python + vLLM (CUDA) ==="

apt update
apt install -y python3 python3-pip python3-venv git

python3 -m venv /opt/vllm-venv
source /opt/vllm-venv/bin/activate

# Install a recent vLLM that supports Blackwell / NVFP4 well
pip install --upgrade pip
pip install "vllm>=0.8.0"  # adjust to a known-good version for your Qwen checkpoint

echo "vLLM installed in /opt/vllm-venv"
echo "Activate with: source /opt/vllm-venv/bin/activate"
