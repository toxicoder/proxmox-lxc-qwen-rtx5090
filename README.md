# Proxmox LXC for Qwen3.8-27B NVFP4 on RTX 5090

Reproducible, idempotent setup for serving **Qwen3.8-27B NVFP4** at **full native 262,144 token context** on an NVIDIA RTX 5090 inside a Proxmox LXC.

**Optional secondary** (not the default): **Qwen4-35B-A3B NVFP4** at 262k with vision enabled, optimized for tok/s. Only one model runs at a time.

All scripts are safe to re-run.

## Defaults (primary: Qwen3.8-27B on single RTX 5090)

| Item | Value |
|------|-------|
| Model | `nvidia/Qwen3.8-27B-NVFP4` |
| Context length | **262,144** |
| Max sequences | **4** |
| Max batched tokens | **4096** |
| GPU memory util | **1.0** (vLLM 0.34+ extensible KV cache) |
| Multimodal | **disabled** (text-only; frees encoder budget) |
| KV cache | **fp8** (calibrated scales shipped with checkpoint) |
| Port | 8000 (OpenAI-compatible) |
| Engine | vLLM |
| CTID | 200 |

These values are the defaults in `launch-vllm.sh` and the systemd service. Weights occupy ~19.8–21 GiB; FP8 KV for a full 262k request needs ~8.45 GiB. Disabling the multimodal encoder + GPU util 1.0 + expandable segments leaves enough headroom. Override with `MAX_LEN`, `MAX_NUM_SEQS`, `GPU_UTIL`, or `ENABLE_MM=1` if needed.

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

# Model + launch scripts + autostart (Qwen3.8-27B at 262144 by default)
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-vllm.sh?$(date +%s)" -o /opt/launch-vllm.sh && chmod +x /opt/launch-vllm.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-sglang.sh?$(date +%s)" -o /opt/launch-sglang.sh && chmod +x /opt/launch-sglang.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/06-enable-autostart.sh?$(date +%s)" | bash
```

The service starts automatically on container boot at the optimal 262k defaults (no extra flags required). Shell access via `pct enter` is unchanged.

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

# Re-enable multimodal on Qwen3.8 (may not fit 262k)
ENABLE_MM=1 /opt/launch-vllm.sh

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

## Optional secondary: Qwen4-35B-A3B NVFP4 (262k + vision, tok/s optimized)

**Not the default.** Only one model runs at a time. Launching either script stops the other.

Uses the RadixArk NVFP4 checkpoint (experts stay on GPU; FP8 PLE/n-gram table is offloaded to host RAM). Optimized for decode speed on a single RTX 5090.

**Requirements**
- ~25 GiB free host RAM for the PLE table
- SGLang installed (recommended for max tok/s) or vLLM ≥ 0.34

**Recommended launch (highest tok/s): SGLang + built-in MTP/NEXTN-3**

```bash
# Stop the primary service first (safe even if already stopped)
systemctl stop qwen-vllm || true

curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash -s -- qwen4-35b-a3b-nvfp4

# Starts SGLang (tok/s optimized). Script also stops qwen-vllm if it is still running.
/opt/launch-sglang.sh

# 262k context:
/opt/launch-sglang.sh --long-context
```

**Alternative (vLLM, still 262k + vision):**

```bash
systemctl stop qwen-vllm || true
export MODEL=/models/Qwen4-35B-A3B-NVFP4
/opt/launch-vllm.sh          # max-num-seqs 2 for better single-user tok/s
# or MAX_NUM_SEQS=1 /opt/launch-vllm.sh
```

The vLLM path automatically:
- Sets `--max-model-len 262144`
- Enables vision and caps images at ~4 MP so the encoder does not starve the KV budget
- Uses NVFP4 KV + MTP-3 + qwen4 parsers
- Leaves GPU util at 1.0

**Switch back to primary Qwen3.8 (262144 defaults):**
```bash
systemctl start qwen-vllm
# or reboot — the systemd unit always starts the primary model at 262144
```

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
