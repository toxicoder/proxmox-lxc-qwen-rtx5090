# Proxmox LXC for Serving Qwen 27B on RTX 5090

Reproducible, idempotent setup for running an LXC container on Proxmox VE that serves Qwen 3.x / Qwen3.8-27B on an NVIDIA RTX 5090.

**Tested against:** Proxmox kernel `7.0.14-31-pve` and NVIDIA driver R620 (620.85.02).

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
- Ready-to-use LXC template published as an OCI artifact to GHCR

## 1. Host Bootstrap

```bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/bootstrap.sh?$(date +%s)" | bash
```

This installs the NVIDIA driver (or skips if already correct), downloads the Ubuntu 24.04 template, creates CT 200, and passes through the GPU devices.

## 2. Inside the Container

**Do not chain commands after `pct enter`.**

```bash
# On the host
pct start 200
pct enter 200

# Now inside the container:
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/03-container-userspace.sh?$(date +%s)" | bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/04-install-vllm.sh?$(date +%s)" | bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05-download-model.sh?$(date +%s)" | bash
```

### Optional: use a specific quantized model

```bash
MODEL_ID="some-org/Qwen3-27B-NVFP4" \
  curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/05-download-model.sh?$(date +%s)" | bash
```

## 3. Serve the Model

Still inside the container:

```bash
# Copy the launch script in (or fetch it)
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/launch-vllm.sh?$(date +%s)" -o /opt/launch-vllm.sh
chmod +x /opt/launch-vllm.sh

# Start serving (adjust MODEL path if you used a different name)
MODEL=/models/Qwen3-27B /opt/launch-vllm.sh
```

The server listens on `0.0.0.0:8000` with an OpenAI-compatible API.

## Using the Pre-built Template (OCI)

```bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/pull-template.sh?$(date +%s)" | bash -s -- latest
```

## Overriding the Driver Version

```bash
DRIVER_VERSION=620.70.10 curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/01-host-driver.sh?$(date +%s)" | bash
```

## Making a Template

Once the container works:

```bash
pct stop 200
pct template 200
```

## License

MIT
