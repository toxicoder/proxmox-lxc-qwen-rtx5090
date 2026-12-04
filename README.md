# Proxmox LXC for Serving Qwen models on RTX 5090

Reproducible, idempotent setup for running an LXC container on Proxmox VE that serves Qwen 3.x / Qwen3.8-27B (NVFP4) or Qwen4-35B-A3B on an NVIDIA RTX 5090.

**Tested against:** Proxmox kernel `7.0.14-31-pve` and NVIDIA driver R620 (620.85.02).

## Models

| Model | Recommended | Approx Size | Notes |
|-------|-------------|-------------|-------|
| **Qwen3.8-27B NVFP4** | `nvidia/Qwen3.8-27B-NVFP4` | ~20-22 GB | Optimal quality/speed fit for 32GB RTX 5090 |
| **Qwen4-35B-A3B** | `unsloth/Qwen4-35B-A3B-GGUF` UD-Q4_K_XL | ~36 GB | Stronger MoE (3B active), 1M context, vision. Tight on 32GB — use lower quant, reduced context, or CPU offload. vLLM day-0 support with special image. |

## Key Paths & Endpoints

| Item | Value |
|------|-------|
| **API Port** | **8000** (OpenAI-compatible) |
| **Default Context Length** | **131,072 tokens (128k)** |
| API Base URL | `http://<container-ip>:8000` |
| Chat endpoint | `http://<container-ip>:8000/v1/chat/completions` |
| Health check | `http://<container-ip>:8000/health` |
| Model weights | `/models/...` |
| Launch script | `/opt/launch-vllm.sh` |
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
- End-to-end: driver → container → userspace → vLLM → model download → serving
- **Auto-starts the model server on container boot** (systemd)
- Shell access remains fully available via `pct enter`
- Default context length: **128k** (native max is 1M for Qwen4)
- Ready-to-use LXC template published as an OCI artifact to GHCR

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
# or for Qwen4:
# curl -fsSL ".../05c-download-model.sh?$(date +%s)" | bash -s -- qwen4-35b-a3b

curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-vllm.sh?$(date +%s)" -o /opt/launch-vllm.sh
chmod +x /opt/launch-vllm.sh
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/06-enable-autostart.sh?$(date +%s)" | bash
```

The last command installs a systemd service (`qwen-vllm`) that starts the model server automatically whenever the container starts. You can still enter the container anytime with `pct enter 200`.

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

## Notes for Qwen4 on RTX 5090

- vLLM has day-0 support. Use the `vllm/vllm-openai:qwen4` image if possible, or ensure your vLLM is recent.
- Recommended flags include `--kv-cache-dtype nvfp4`, `--tool-call-parser qwen4`, `--reasoning-parser qwen4`, and MTP speculative decoding.
- UD-Q4_K_XL (~36GB) is tight; try UD-IQ4_XS or lower, or enable CPU offload / reduced `--max-model-len`.
- Official FP8 checkpoint is larger; prefer quantized GGUF or community quants that fit in 32GB.

## License

MIT
