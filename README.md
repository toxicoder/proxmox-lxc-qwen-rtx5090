# Proxmox LXC for Qwen3.8-27B NVFP4 on RTX 5090

Reproducible, idempotent setup for serving **Qwen3.8-27B NVFP4** at **262,144 token context** on an NVIDIA RTX 5090 inside a Proxmox LXC.

All scripts are safe to re-run.

## Defaults

| Item | Value |
|------|-------|
| Model | `nvidia/Qwen3.8-27B-NVFP4` |
| Context length | **262,144** |
| Max sequences | **8** |
| GPU memory util | **1.0** |
| Multimodal | **disabled** (text-only; frees encoder cache for 262k) |
| Port | 8000 (OpenAI-compatible) |
| Engine | vLLM |
| CTID | 200 |

These values are the defaults in `launch-vllm.sh` and the systemd service. The Qwen3.8 model is multimodal; the default vision/video encoder budget consumes GPU memory that is required for the full 262k text context on a 32 GB card. Override with `MAX_LEN`, `MAX_NUM_SEQS`, `GPU_UTIL`, or `ENABLE_MM=1` if needed.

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

# Model + launch scripts + autostart
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-vllm.sh?$(date +%s)" -o /opt/launch-vllm.sh && chmod +x /opt/launch-vllm.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-sglang.sh?$(date +%s)" -o /opt/launch-sglang.sh && chmod +x /opt/launch-sglang.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/06-enable-autostart.sh?$(date +%s)" | bash
```

The service starts automatically on container boot at the 262k default. Shell access via `pct enter` is unchanged.

### 3. Verify

```bash
curl http://<container-ip>:8000/v1/models
systemctl status qwen-vllm
journalctl -u qwen-vllm -f
```

## Overrides

```bash
# Temporary shorter context / higher concurrency
MAX_NUM_SEQS=16 MAX_LEN=131072 /opt/launch-vllm.sh

# Re-enable multimodal (may not fit 262k)
ENABLE_MM=1 /opt/launch-vllm.sh

# Permanent (systemd drop-in)
mkdir -p /etc/systemd/system/qwen-vllm.service.d
cat > /etc/systemd/system/qwen-vllm.service.d/override.conf << 'EOF'
[Service]
Environment="MAX_LEN=131072"
Environment="MAX_NUM_SEQS=16"
EOF
systemctl daemon-reload
systemctl restart qwen-vllm
```

## Optional: Qwen4-35B-A3B

```bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash -s -- qwen4-35b-a3b-nvfp4
export MODEL=/models/Qwen4-35B-A3B-NVFP4
/opt/launch-vllm.sh
# Prefer SGLang for speed: /opt/launch-sglang.sh
```

Experts stay on GPU; FP8 PLE is offloaded (~25 GiB host RAM).

## Paths

| Item | Path |
|------|------|
| Model | `/models/Qwen3.8-27B-NVFP4` |
| Launch script | `/opt/launch-vllm.sh` |
| Virtualenv | `/opt/vllm-venv` |
| Service | `qwen-vllm` |
| Config | `/etc/pve/lxc/200.conf` |

## License

MIT
