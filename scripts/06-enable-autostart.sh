#!/usr/bin/env bash
# Install and enable a systemd service that starts vLLM on container boot.
# Run INSIDE the LXC. Idempotent. Shell access remains available.
# Defaults to optimal Qwen4-35B-A3B-NVFP4 settings: 262144 context, vision enabled,
# max-num-seqs 2, max-num-batched-tokens 4096, GPU util 1.0, NVFP4 KV, MTP-3.
set -euo pipefail

log()       { echo -e "\033[0;34m[INFO]\033[0m $*"; }
log_ok()    { echo -e "\033[0;32m[OK]\033[0m $*"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $*" >&2; }
die()       { log_error "$*"; exit 1; }

if [[ $EUID -ne 0 ]]; then
  die "Run as root inside the container."
fi

if [[ -f /etc/pve/version ]] || command -v pveversion >/dev/null 2>&1; then
  die "This script must be run INSIDE the LXC, not on the Proxmox host."
fi

MODEL="${MODEL:-/models/Qwen4-35B-A3B-NVFP4}"
LAUNCH_SCRIPT="/opt/launch-vllm.sh"
SERVICE_NAME="qwen-vllm"
SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"
DROPIN_DIR="/etc/systemd/system/${SERVICE_NAME}.service.d"

if [[ ! -x "${LAUNCH_SCRIPT}" ]]; then
  die "Launch script not found at ${LAUNCH_SCRIPT}. Download it first."
fi

if [[ ! -d "${MODEL}" ]]; then
  die "Model directory not found: ${MODEL}\nRun 05c-download-model.sh first."
fi

# Remove any old drop-ins that might force GPU_UTIL=0.95 or other overrides
if [[ -d "${DROPIN_DIR}" ]]; then
  log "Removing old systemd drop-ins..."
  rm -rf "${DROPIN_DIR}"
fi

log "Installing systemd unit ${SERVICE_NAME}.service (optimal 262k Qwen4 defaults)..."

cat > "${SERVICE_FILE}" << EOF
[Unit]
Description=Qwen4-35B-A3B NVFP4 vLLM Server (262144 context, vision enabled)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
Environment="MODEL=${MODEL}"
Environment="MAX_LEN=262144"
Environment="MAX_NUM_SEQS=2"
Environment="MAX_NUM_BATCHED_TOKENS=4096"
Environment="GPU_UTIL=1.0"
Environment="ENABLE_MM=1"
Environment="VLLM_ATTENTION_BACKEND=TRITON_ATTN"
Environment="VLLM_USE_FLASHINFER_SAMPLER=0"
Environment="PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True"
ExecStart=${LAUNCH_SCRIPT}
Restart=on-failure
RestartSec=10
TimeoutStartSec=600
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable "${SERVICE_NAME}.service"
systemctl restart "${SERVICE_NAME}.service" || true

log_ok "Service ${SERVICE_NAME} installed and enabled (optimal 262k Qwen4 defaults)."
log "Status: systemctl status ${SERVICE_NAME}"
log "Logs:   journalctl -u ${SERVICE_NAME} -f"
log "Shell access is unchanged — you can still pct enter the container."
