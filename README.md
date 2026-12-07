# Proxmox LXC for Serving Qwen3.8-27B NVFP4 on RTX 5090

Reproducible, idempotent setup for running an LXC container on Proxmox VE that serves **Qwen3.8-27B NVFP4** at **262,144 token context** on an NVIDIA RTX 5090.

**Tested against:** Proxmox kernel `7.0.14-31-pve` and NVIDIA driver R620 (620.85.02).

## Intended Default

| Item | Value |
|------|-------|
| **Model** | Qwen3.8-27B NVFP4 (`nvidia/Qwen3.8-27B-NVFP4`) |
| **Context length** | **262,144 tokens** |
| **Max concurrent sequences** | **8** (`--max-num-seqs 8`) |
| **GPU memory utilization** | 0.95 |
| **Approx VRAM** | ~20-22 GB weights + KV cache |
| **Engine** | vLLM |

This configuration is the primary target of the repository. The model fits fully on the GPU with room for a full native 256k context window when launched with the long-context settings.

## Concurrency

With `--long-context` the launch script sets:

- `--max-model-len 262144`
- `--max-num-seqs 8`
- `--gpu-memory-utilization 0.95`

This means the server can handle **up to 8 concurrent requests** while still advertising a 262k context window. In practice:

- A single long request can use nearly the full 262k.
- Multiple concurrent requests share the KV cache pool, so average usable context per request drops as concurrency increases.
- For higher throughput with shorter prompts you can raise concurrency (and optionally lower max context) by overriding the environment variables before launch:

```bash
MAX_NUM_SEQS=16 MAX_LEN=131072 /opt/launch-vllm.sh --long-context
```

Or set them permanently in the systemd drop-in.

## Other Models

| Model | Recommended Repo | Notes |
|-------|------------------|-------|
| Qwen4-35B-A3B NVFP4 | `RadixArk/Qwen4-35B-A3B-NVFP4` | Optional. Experts on GPU, FP8 PLE offloaded (~25 GiB host RAM). Higher speed with SGLang. |
| Qwen4 GGUF fallback | `unsloth/Qwen4-35B-A3B-GGUF` (UD-Q4_K_XL) | llama.cpp + MTP path. |

## Key Paths & Endpoints

| Item | Value |
|------|-------|
| **API Port** | **8000** (OpenAI-compatible) |
| **Default Context Length** | **262,144 tokens** |
| **Default Max Sequences** | **8** (with `--long-context`) |
| API Base URL | `http://<container-ip>:8000` |
| Chat endpoint | `http://<container-ip>:8000/v1/chat/completions` |
| Health check | `http://<container-ip>:8000/health` |
| Model weights | `/models/Qwen3.8-27B-NVFP4` |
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
- **Intended default: Qwen3.8-27B NVFP4 @ 262,144 context, 8 concurrent sequences**
- `--long-context` flag (already the recommended launch mode for 262k)
- Ready-to-use LXC template published as an OCI artifact to GHCR
- Optional Qwen4 support (NVFP4 + SGLang or GGUF)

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

# Download the default model (Qwen3.8-27B NVFP4)
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash

# Launch scripts
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-vllm.sh?$(date +%s)" -o /opt/launch-vllm.sh
chmod +x /opt/launch-vllm.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-sglang.sh?$(date +%s)" -o /opt/launch-sglang.sh
chmod +x /opt/launch-sglang.sh

curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/06-enable-autostart.sh?$(date +%s)" | bash
```

The last command installs a systemd service (`qwen-vllm`) that starts the model server automatically whenever the container starts. You can still enter the container anytime with `pct enter 200`.

**Launch at the intended 262,144 context:**
```bash
/opt/launch-vllm.sh --long-context
```

Or make it permanent for the systemd service:
```bash
mkdir -p /etc/systemd/system/qwen-vllm.service.d
cat > /etc/systemd/system/qwen-vllm.service.d/long-context.conf << 'EOF'
[Service]
ExecStart=
ExecStart=/opt/launch-vllm.sh --long-context
EOF
systemctl daemon-reload
systemctl restart qwen-vllm
```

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

## Optional: Qwen4-35B-A3B

For the optional Qwen4 path:

```bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash -s -- qwen4-35b-a3b-nvfp4
export MODEL=/models/Qwen4-35B-A3B-NVFP4
/opt/launch-vllm.sh --long-context
# or for higher speed:
# /opt/launch-sglang.sh --long-context
```

- Experts stay on the GPU; FP8 PLE table is offloaded (`--ple-offload-embedding`, ~25 GiB host RAM).
- Prefer SGLang for maximum speed on this model.
- SGLang cookbook: https://docs.sglang.io/cookbook/autoregressive/Qwen/Qwen4-35B-A3B

## License

MIT
