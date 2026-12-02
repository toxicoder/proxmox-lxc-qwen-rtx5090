# Proxmox LXC for Serving Qwen 27B on RTX 5090

Reproducible, idempotent setup for running an LXC container on Proxmox VE that serves Qwen 3.x / Qwen3.8-27B on an NVIDIA RTX 5090.

**Tested against:** Proxmox kernel `7.0.14-31-pve` and NVIDIA driver R620 (620.85.02).

## Key Paths & Endpoints

| Item | Value |
|------|-------|
| **API Port** | **8000** (OpenAI-compatible) |
| **Default Context Length** | **131,072 tokens (128k)** |
| API Base URL | `http://<container-ip>:8000` |
| Chat endpoint | `http://<container-ip>:8000/v1/chat/completions` |
| Health check | `http://<container-ip>:8000/health` |
| Model weights | `/models/Qwen3.8-27B-NVFP4` |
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
- Default context length: **128k** (native max is 262k)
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
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05c-download-model.sh?$(date +%s)" | bash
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

## License

MIT
