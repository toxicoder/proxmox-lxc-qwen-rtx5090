# Proxmox LXC for Serving Qwen 27B on RTX 5090

Reproducible, idempotent setup for running an LXC container on Proxmox VE that serves Qwen 3.x / Qwen3.8-27B (NVFP4) on an NVIDIA RTX 5090.

**Tested against:** Proxmox kernel `7.0.14-31-pve` and NVIDIA driver R620 (620.85.02).

## Features

- Idempotent scripts (safe to re-run)
- Clear colored logging
- Robust error handling and early exits
- Pinned driver version (easy to override)
- Device passthrough via modern `pct set --devN`
- Ready to turn into a Proxmox template

## Quick Start

```bash
# On the Proxmox host
git clone https://github.com/toxicoder/proxmox-lxc-qwen-rtx5090.git
cd proxmox-lxc-qwen-rtx5090

bash scripts/01-host-driver.sh
bash scripts/02-create-lxc.sh 200 local-zfs   # choose your CTID and storage

# Inside the container
pct enter 200
bash /path/to/scripts/03-container-userspace.sh
bash /path/to/scripts/04-install-vllm.sh
```

Copy the scripts into the container or mount the repo as needed.

## Overriding the Driver Version

```bash
DRIVER_VERSION=620.70.10 bash scripts/01-host-driver.sh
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
