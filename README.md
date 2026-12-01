# Proxmox LXC for Serving Qwen 27B on RTX 5090

Reproducible setup for running an LXC container on Proxmox VE that serves Qwen 3.x / Qwen3.8-27B (NVFP4) on an NVIDIA RTX 5090.

**Tested against:** Proxmox kernel `7.0.14-31-pve` and NVIDIA driver R620 (620.85.02+).

## Why LXC + Device Passthrough

- Near bare-metal GPU performance
- Low overhead compared to full PCI passthrough VM
- Host owns the kernel driver; container gets matching userspace only
- Easy to snapshot / template once working

## Prerequisites

- Proxmox VE 9.x with kernel 7.0.14-xx (or later in the 7.0 series)
- NVIDIA RTX 5090 installed and visible on the host (`lspci`)
- Internet access on host and container

## Quick Start

1. **Host driver** (run on Proxmox host as root):
   ```bash
   bash scripts/01-host-driver.sh
   ```

2. **Create and configure LXC** (still on host):
   ```bash
   bash scripts/02-create-lxc.sh <CTID> <STORAGE>
   # Example: bash scripts/02-create-lxc.sh 200 local-zfs
   ```

3. **Inside the container** (after start):
   ```bash
   bash scripts/03-container-userspace.sh
   bash scripts/04-install-vllm.sh
   ```

4. Launch the server (see `scripts/launch-vllm.sh`).

## Driver Version Policy

Always use a matching R620+ driver on host and inside the LXC.
Current recommended: **620.85.02** (or newer in the 620 branch).

The scripts pin a version; update `DRIVER_VERSION` at the top of the scripts if you want a different point release.

## Making a Template

Once the container is fully set up and tested:

```bash
pct stop <CTID>
pct template <CTID>
```

You can then clone the template for new instances. Device passthrough rules are preserved on clones in modern Proxmox.

## License

MIT
