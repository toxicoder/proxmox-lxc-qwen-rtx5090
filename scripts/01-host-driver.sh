#!/usr/bin/env bash
# Run on the Proxmox host as root
set -euo pipefail

DRIVER_VERSION="${DRIVER_VERSION:-620.85.02}"
DRIVER_URL="https://us.download.nvidia.com/XFree86/Linux-x86_64/${DRIVER_VERSION}/NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"

echo "=== Installing NVIDIA ${DRIVER_VERSION} on host (kernel $(uname -r)) ==="

apt update
apt install -y build-essential dkms pve-headers-$(uname -r) proxmox-default-headers wget

# Blacklist conflicting drivers
cat > /etc/modprobe.d/blacklist-gpu.conf <<EOF
blacklist nouveau
options nouveau modeset=0
blacklist nova
blacklist nova_core
options nova modeset=0
EOF

update-initramfs -u -k all

echo "Reboot required if this is the first blacklist. Continue after reboot if needed."
# Uncomment the next line if you want the script to reboot automatically
# reboot

mkdir -p /opt/nvidia
cd /opt/nvidia
wget -N "${DRIVER_URL}"
chmod +x "NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run"

./NVIDIA-Linux-x86_64-${DRIVER_VERSION}.run \
  --dkms \
  --no-questions \
  --ui=none \
  --disable-nouveau \
  --kernel-module-type=open

systemctl enable --now nvidia-persistenced || true

echo "=== Verification ==="
nvidia-smi
dkms status
ls -l /dev/nvidia* || true
echo "Host driver install complete. Note the version string above."
