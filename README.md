# Proxmox LXC for Serving Qwen models on RTX 5090

Reproducible, idempotent setup for running an LXC container on Proxmox VE that serves **Qwen3.8-27B (NVFP4)** or **Qwen4-35B-A3B (NVFP4)** on an NVIDIA RTX 5090.

**Tested against:** Proxmox kernel `7.0.14-31-pve` and NVIDIA driver R620 (620.85.02).

## Models (Recommended for RTX 5090)

| Model | Recommended Repo | Approx Size | Notes |
|-------|------------------|-------------|-------|
| **Qwen3.8-27B NVFP4** | `nvidia/Qwen3.8-27B-NVFP4` | ~20-22 GB | Excellent quality/speed fit. Full GPU resident. |
| **Qwen4-35B-A3B NVFP4** | `RadixArk/Qwen4-35B-A3B-NVFP4` | ~47 GB (experts on GPU, PLE offloaded) | **Best option for 5090**. Experts stay on GPU; FP8 PLE (~25 GiB) offloaded to host RAM. Reported ~250–512 tok/s with SGLang + speculative decoding. |
| Qwen4 GGUF fallback | `unsloth/Qwen4-35B-A3B-GGUF` (UD-Q4_K_XL) | ~36 GB | Good with llama.cpp + MTP (~175–220 tok/s). Prefer NVFP4 when using vLLM/SGLang. |

**Why RadixArk NVFP4 for Qwen4 on 5090?**  
BF16/FP8 checkpoints do not fit in 32 GB VRAM. The RadixArk NVFP4 quant keeps all routed experts on the GPU while only the large n-gram (PLE) table is offloaded. Day-0 SGLang recipes confirm this configuration works and delivers high throughput.

## Key Paths & Endpoints

| Item | Value |
|------|-------|
| **API Port** | **8000** (OpenAI-compatible) |
| **Default Context Length** | **131,072 tokens (128k)** |
| **Long Context** | Use `--long-context` (see below) |
| API Base URL | `http://<container-ip>:8000` |
| Chat endpoint | `http://<container-ip>:8000/v1/chat/completions` |
| Health check | `http://<container-ip>:8000/health` |
| Model weights | `/models/...` |
| Launch script (vLLM) | `/opt/launch-vllm.sh` |
| Launch script (SGLang) | `/opt/launch-sglang.sh` |
| Virtualenv | `/opt/vllm-venv` |
| Systemd service | `qwen-vllm` |
| Default CTID | `200` |

## Features

- Idempotent scripts (safe to re-run)
- Clear colored logging
- Robust error handling and early exits
- Pinned driver version (easy to override)
- Device passthrough via modern `pct set --devN` (only existing nodes)
- Zero-dependency host bootstrap via `curl`
- All scripts are fully pipe-safe under `set -u`
- Container scripts refuse to run on the Proxmox host
- End-to-end: driver → container → userspace → model download → serving
- **Auto-starts the model server on container boot** (systemd)
- Shell access remains fully available via `pct enter`
- Default context length: **128k** (native max is 1M for Qwen4)
- `--long-context` flag for higher context (262k on Qwen3.8 / practical 131k–262k on Qwen4)
- Ready-to-use LXC template published as an OCI artifact to GHCR
- Qwen4-aware launch scripts (correct parsers, NVFP4 KV cache, MTP)

## 1. Host Bootstrap

```bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/bootstrap.sh?$(date +%s)" | bash
```

## 2. Inside the Container

```bash
pct start 200
pct enter 200

curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/03-container-userspace.sh?$(date +%s)" | bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/04-install-vllm.sh?$(date +%s)" | bash

# Download model (default is Qwen3.8-27B NVFP4)
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash

# Best for Qwen4 on 5090 (RadixArk NVFP4):
# curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash -s -- qwen4-35b-a3b-nvfp4

# Launch scripts
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-vllm.sh?$(date +%s)" -o /opt/launch-vllm.sh
chmod +x /opt/launch-vllm.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-sglang.sh?$(date +%s)" -o /opt/launch-sglang.sh
chmod +x /opt/launch-sglang.sh

curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/06-enable-autostart.sh?$(date +%s)" | bash
```

The last command installs a systemd service (`qwen-vllm`) that starts the model server automatically whenever the container starts. You can still enter the container anytime with `pct enter 200`.

**For Qwen4**, set the model path before starting (or edit the service):
```bash
export MODEL=/models/Qwen4-35B-A3B-NVFP4
/opt/launch-vllm.sh
# or for higher speed:
# /opt/launch-sglang.sh
```

**Long context** (higher context + tuned memory settings for RTX 5090):
```bash
/opt/launch-vllm.sh --long-context
# or
/opt/launch-sglang.sh --long-context
```
This raises max context (262k for Qwen3.8, 131k for Qwen4 SGLang path) and automatically sets higher GPU utilization + lower concurrency so the longer KV cache fits.

## Service Management (inside container)

```bash
systemctl status qwen-vllm
journalctl -u qwen-vllm -f
systemctl restart qwen-vllm
```

## Quick API Test

Once the container is running and the service is up:

```bash
# From the host or another machine on the network
curl http://<container-ip>:8000/v1/models
```

## Using the Pre-built Template (OCI)

```bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/pull-template.sh?$(date +%s)" | bash -s -- latest
```

## Notes for Qwen4 on RTX 5090 (Best = NVFP4 + SGLang)

**Recommended:** `RadixArk/Qwen4-35B-A3B-NVFP4`

- All routed experts stay on the GPU.
- Only the FP8 PLE (n-gram embedding) table is offloaded to host RAM (`--ple-offload-embedding`, ~25 GiB host RAM needed).
- Reported decode speed: **~250 tok/s** (end-to-end) up to **~512 tok/s** with SGLang + DFlash2 on RTX 5090.
- vLLM day-0 support exists; for maximum speed prefer SGLang with the official recipes.
- Key flags (vLLM): `--kv-cache-dtype nvfp4`, `--attention-config.indexer_kv_dtype fp8`, MTP speculative decoding, `--tool-call-parser qwen4`, `--reasoning-parser qwen4`.
- SGLang cookbook: https://docs.sglang.io/cookbook/autoregressive/Qwen/Qwen4-35B-A3B
- Use `--long-context` on either launch script for higher context with automatic memory tuning.

GGUF fallback (Unsloth UD-Q4_K_XL) works well with llama.cpp + MTP if you prefer that stack (~175–220 tok/s).

## License

MIT
