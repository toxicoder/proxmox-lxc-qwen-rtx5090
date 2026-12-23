# Proxmox LXC for Qwen4-35B-A3B NVFP4 on RTX 5090

Reproducible, idempotent setup for serving **Qwen4-35B-A3B NVFP4** at **full 262,144 token context with vision enabled** on an NVIDIA RTX 5090 inside a Proxmox LXC.

**Optional secondary** (not the default): **Qwen3.8-27B NVFP4** at 262k (text-only). Only one model runs at a time.

All scripts are safe to re-run.

## Defaults (primary: Qwen4-35B-A3B on single RTX 5090)

| Item | Value |
|------|-------|
| Model | `RadixArk/Qwen4-35B-A3B-NVFP4` |
| Context length | **262,144** |
| Max sequences | **2** (tok/s tuned, supports 2 concurrent streams) |
| Max batched tokens | **4096** (gives MTP-3 enough prefill headroom) |
| GPU memory util | **1.0** (vLLM extensible KV cache) |
| Multimodal | **enabled** (vision, images capped at ~4 MP) |
| KV cache | **nvfp4** + MTP-3 speculative decoding |
| Port | 8000 (OpenAI-compatible) |
| Engine | vLLM (nightly / 0.36+ for native Qwen4 MoE) |
| CTID | 200 |

These values are the defaults in `launch-vllm.sh` and the systemd service. Requires ~25 GiB free host RAM for the FP8 PLE/n-gram table offload. Override with `MAX_LEN`, `MAX_NUM_SEQS`, `MAX_NUM_BATCHED_TOKENS`, `GPU_UTIL`, or `ENABLE_MM=0` if needed.

## Starting and stopping the backend

All commands below are run **inside the container** (`pct enter 200`).

### Start / stop / restart (systemd — recommended)

The primary Qwen4 service is managed by systemd and starts automatically on container boot.

```bash
# Start (or start if stopped)
systemctl start qwen-vllm

# Stop
systemctl stop qwen-vllm

# Restart (picks up script or env changes)
systemctl restart qwen-vllm

# Enable / disable boot autostart
systemctl enable qwen-vllm
systemctl disable qwen-vllm

# Status and live logs
systemctl status qwen-vllm
journalctl -u qwen-vllm -f
```

### Manual launch (foreground, for testing)

```bash
# Default primary model (Qwen4, 262k, vision, MTP-3, 4096 batched tokens)
/opt/launch-vllm.sh

# With overrides
MAX_NUM_SEQS=1 /opt/launch-vllm.sh
ENABLE_MM=0 /opt/launch-vllm.sh
MAX_NUM_BATCHED_TOKENS=8192 /opt/launch-vllm.sh
```

Stop a foreground process with `Ctrl+C`.

### Quick health check

```bash
curl http://127.0.0.1:8000/v1/models
```

## Concurrency

The default `max-num-seqs=2` means the server can handle **up to 2 concurrent streams/requests**.

- **Short-to-medium contexts**: Two concurrent streams work well and are the intended default for balanced tok/s on a single RTX 5090.
- **Long contexts (near 262k)**: Memory pressure rises. Two full-length 262k requests may not fit simultaneously in the remaining KV cache; one or both can be limited or queued. In that case lower `MAX_NUM_SEQS` or `MAX_LEN`.
- **Higher concurrency**: Increase `MAX_NUM_SEQS` (e.g. 4 or 8). This trades per-request speed for more parallel capacity and often requires a shorter max context to stay within 32 GB VRAM.

Examples:
```bash
# Temporary higher concurrency with shorter context
MAX_NUM_SEQS=4 MAX_LEN=131072 /opt/launch-vllm.sh

# Single-stream max speed
MAX_NUM_SEQS=1 /opt/launch-vllm.sh
```

The secondary Qwen3.8 path defaults to `max-num-seqs=4`.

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

## Troubleshooting: "Can't initialize NVML" / RuntimeError: Failed to infer device type

This is the most common startup failure. It means the container cannot talk to the NVIDIA driver (NVML).

**Symptoms in journalctl:**
```
UserWarning: Can't initialize NVML
RuntimeError: Failed to infer device type
```

**Fix (run on the Proxmox host):**
```bash
# Preferred robust fix (dynamic majors + mode=0666 mounts)
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/fix-lxc-devices-manual.sh?$(date +%s)" | bash -s -- 200
```

Then re-enter the container and confirm:
```bash
pct enter 200
nvidia-smi          # must succeed and show the RTX 5090
ls -l /dev/nvidia*
```

If `nvidia-smi` still fails inside the container:
1. Confirm it works on the **host**: `nvidia-smi`
2. Re-run the fix script above
3. Restart the container: `pct stop 200 && pct start 200`
4. Check device nodes exist on the host: `ls -l /dev/nvidia*`

Once `nvidia-smi` works inside the container, restart the service:
```bash
systemctl restart qwen-vllm
```

## Overrides

```bash
# Temporary shorter context / higher concurrency (still uses the primary model)
MAX_NUM_SEQS=8 MAX_LEN=131072 /opt/launch-vllm.sh

# Force text-only on Qwen4
ENABLE_MM=0 /opt/launch-vllm.sh

# Higher prefill throughput
MAX_NUM_BATCHED_TOKENS=8192 /opt/launch-vllm.sh

# Permanent (systemd drop-in) — example of reducing context / raising concurrency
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
