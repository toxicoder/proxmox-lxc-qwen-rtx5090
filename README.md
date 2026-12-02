# Proxmox LXC for Serving Qwen 27B on RTX 5090

Reproducible, idempotent setup for running an LXC container on Proxmox VE that serves Qwen 3.x / Qwen3.8-27B (NVFP4) on an NVIDIA RTX 5090.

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
- Ready-to-use LXC template published as an OCI artifact to GHCR

## Zero-Dependency Host Bootstrap (recommended)

On a fresh Proxmox host you only need `curl` (already present):

```bash
# Default CTID 200, storage local-lvm
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/bootstrap.sh?$(date +%s)" | bash

# Or specify CTID and storage
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/bootstrap.sh?$(date +%s)" | bash -s -- 201 local-zfs
```

This will:
1. Install the NVIDIA driver on the host (or skip if already correct)
2. Download the Ubuntu 24.04 template if needed
3. Create and configure the LXC with GPU device passthrough

## Inside the Container (important)

**Do not chain commands after `pct enter`.** If the container is not running, `pct enter` fails and the following commands would run on the host.

Correct sequence:

```bash
# 1. Make sure the container is running
pct start 200

# 2. Enter the container (you will get a new shell prompt)
pct enter 200

# 3. Now you are inside the container. Run the setup scripts:
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/03-container-userspace.sh?$(date +%s)" | bash
curl -fsSL "https://raw.githubusercontent.com/toxicoder/proxmox-lxc-qwen-rtx5090/main/scripts/04-install-vllm.sh?$(date +%s)" | bash
```

The container scripts will refuse to run if they detect they are on the Proxmox host.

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

Clones preserve the GPU device passthrough rules.

## License

MIT
