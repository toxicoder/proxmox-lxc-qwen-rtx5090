#!/usr/bin/env bash
# Run INSIDE the LXC
set -euo pipefail

DRIVER_VERSION="${DRIVER_VERSION:-620.85.02}"
DRIVER_URL="https://us.download.nvidia.com/XFree86/Linux-x86_64/${DRIVER_VERSION}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"

echo "=== Installing NVIDIA userspace ${DRIVER_VERSION} inside container ==="

apt update
apt install -y wget

mkdir -p /opt/nvidia
cd /opt/nvidia
wget -N "${DRIVER_URL}"
chmod +x "NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"

./NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run \
  --no-kernel-module \
  --no-questions \
  --ui=none \
  --no-opengl-files

echo "=== Verification ==="
nvidia-smi
echo "Userspace install complete. Versions must match the host."
