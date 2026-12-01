# Proxmox LXC for Serving Qwen 27B on RTX 5090

Reproducible, idempotent setup for running an LXC container on Proxmox VE that serves Qwen 3.x / Qwen3.8-27B (NVFP4) on an NVIDIA RTX 5090.

**Tested against:** Proxmox kernel `7.0.14-31-pve` and NVIDIA driver R620 (620.85.02).

## Features

- Idempotent scripts (safe to re-run)
- Clear colored logging
- Robust error handling and early exits
- Pinned driver version (easy to override)
- Device passthrough via modern `pct set --devN`
- Ready-to-use LXC template published as an OCI artifact to GHCR

## Quick Start (from source)

```bash
# On the Proxmox host
git clone https://github.com/toxicoder/proxmox-lxc-qwen-rtx5090.git
cd proxmox-lxc-qwen-rtx5090

bash scripts/01-host-driver.sh
bash scripts/02-create-lxc.sh 200 local-zfs   # choose your CTID and storage

# Inside the container
pct enter 200
bash /opt/scripts/03-container-userspace.sh   # or copy scripts in
bash /opt/scripts/04-install-vllm.sh
```

## Using the Pre-built Template (OCI)

A pre-built LXC template is published to GitHub Container Registry on every tag.

```bash
# Install oras if needed, then:
bash scripts/pull-template.sh latest
# Template lands in /var/lib/vz/template/cache/
```

Then create a container normally with `pct create` using `local:vztmpl/proxmox-lxc-qwen-rtx5090.tar.zst`.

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
