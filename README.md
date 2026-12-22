# Proxmox LXC for Qwen4-35B-A3B NVFP4 on RTX 5090

Reproducible, idempotent setup for serving **Qwen4-35B-A3B NVFP4** at **full 262,144 token context with vision enabled** on an NVIDIA RTX 5090 inside a Proxmox LXC.

**Optional secondary** (not the default): **Qwen3.8-27B NVFP4** at 262k (text-only). Only one model runs at a time.

All scripts are safe to re-run.

## Defaults (primary: Qwen4-35B-A3B on single RTX 5090)

| Item | Value |
|------|-------|
| Model | `RadixArk/Qwen4-35B-A3B-NVFP4` |
| Context length | **262,144** |
| Max sequences | **2** (tok/s tuned) |
| Max batched tokens | **2048** |
| GPU memory util | **1.0** (vLLM 0.34+ extensible KV cache) |
| Multimodal | **enabled** (vision, images capped at ~4 MP) |
| KV cache | **nvfp4** + MTP-3 speculative decoding |
| Port | 8000 (OpenAI-compatible) |
| Engine | vLLM |
| CTID | 200 |

These values are the defaults in `launch-vllm.sh` and the systemd service. Requires ~25 GiB free host RAM for the FP8 PLE/n-gram table offload. Override with `MAX_LEN`, `MAX_NUM_SEQS`, `GPU_UTIL`, or `ENABLE_MM=0` if needed.

## Quick Start

### 1. Host (Proxmox)

```bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/bootstrap.sh?$(date +%s)" | bash
```

This installs the NVIDIA driver (if needed) and creates LXC 200 with GPU passthrough. Safe to re-run.

### 2. Inside the container

```bash
pct enter 200

# Userspace driver + vLLM
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/03-container-userspace.sh?$(date +%s)" | bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/04-install-vllm.sh?$(date +%s)" | bash

# Model + launch scripts + autostart (Qwen4-35B-A3B at 262144 + vision by default)
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-vllm.sh?$(date +%s)" -o /opt/launch-vllm.sh && chmod +x /opt/launch-vllm.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-sglang.sh?$(date +%s)" -o /opt/launch-sglang.sh && chmod +x /opt/launch-sglang.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/06-enable-autostart.sh?$(date +%s)" | bash
```

The service starts automatically on container boot at the optimal 262k + vision defaults (no extra flags required). Shell access via `pct enter` is unchanged.

### 3. Verify

```bash
curl http://<container-ip>:8000/v1/models
systemctl status qwen-vllm
journalctl -u qwen-vllm -f
```

## Overrides

```bash
# Temporary shorter context / higher concurrency (still uses the primary model)
MAX_NUM_SEQS=8 MAX_LEN=131072 /opt/launch-vllm.sh

# Force text-only on Qwen4
ENABLE_MM=0 /opt/launch-vllm.sh

# Permanent (systemd drop-in) — example of reducing context
mkdir -p /etc/systemd/system/qwen-vllm.service.d
cat > /etc/systemd/system/qwen-vllm.service.d/override.conf << 'EOF'
[Service]
Environment="MAX_LEN=131072"
Environment="MAX_NUM_SEQS=8"
EOF
systemctl daemon-reload
systemctl restart qwen-vllm
```

To restore the pure 262144 defaults, remove any drop-in and re-run `06-enable-autostart.sh`.

## Optional secondary: Qwen3.8-27B NVFP4 (262k text-only)

**Not the default.** Only one model runs at a time. Launching either script stops the other.

```bash
# Stop the primary service first (safe even if already stopped)
systemctl stop qwen-vllm || true

curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash -s -- qwen3.8-27b-nvfp4

export MODEL=/models/Qwen3.8-27B-NVFP4
/opt/launch-vllm.sh
```

**Switch back to primary Qwen4 (262144 + vision defaults):**
```bash
systemctl start qwen-vllm
# or reboot — the systemd unit always starts the primary model at 262144 with vision
```

## Optional: SGLang for higher tok/s on Qwen4

```bash
systemctl stop qwen-vllm || true
/opt/launch-sglang.sh                  # optimized for decode speed
/opt/launch-sglang.sh --long-context   # 262k
```

## Paths

| Item | Path |
|------|------|
| Model | `/models/Qwen4-35B-A3B-NVFP4` |
| Launch script | `/opt/launch-vllm.sh` |
| Virtualenv | `/opt/vllm-venv` |
| Service | `qwen-vllm` |
| Config | `/etc/pve/lxc/200.conf` |

## License

MIT
