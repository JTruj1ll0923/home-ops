# Talos Home Cluster

A Talos Kubernetes cluster provisioned on Proxmox with dual-NIC networking (LAN + NetBird), managed with GitOps (Flux), Helmfile bootstrap, and `just` as the task runner.

Designed for Proxmox VMs now, physical hardware later — same templates, different provisioning path.

## Architecture

```
┌──────────────────────────────────────────────────────────────────────┐
│                          Proxmox (pve)                               │
│  32 CPU · 125 GB RAM                                                 │
│                                                                      │
│  ┌────────────┐  ┌────────────┐  ┌────────────┐                      │
│  │ talos-cp-01│  │ talos-cp-02│  │ talos-cp-03│  (control-plane)     │
│  │ LAN:.51    │  │ LAN:.52    │  │ LAN:.53    │  2 vCPU / 4 GB / 10G │
│  │ NB:100..51 │  │ NB:100..52 │  │ NB:100..53 │                      │
│  └─────┬──────┘  └─────┬──────┘  └─────┬──────┘                      │
│        └───────────────┼───────────────┘                             │
│                        │                                             │
│              VIP: 192.168.0.50                                       │
│              (Talos Vip, K8s API)                                    │
│                                                                      │
│  ┌─────────────┐  ┌─────────────┐                                    │
│  │ talos-wrk-01│  │ talos-wrk-02│  (workers)                         │
│  │ LAN:.54     │  │ LAN:.55     │  2 vCPU / 4 GB / 10G               │
│  │ NB:100..54  │  │ NB:100..55  │                                    │
│  └─────────────┘  └─────────────┘                                    │
│                                                                      │
│  Networking:                                                         │
│    eth0 → vmbr0 (eno0) → 192.168.0.0/22  [LAN]                       │
│    eth1 → vmbr2 (wt0)  → 100.101.0.0/16   [NetBird]                  │
└──────────────────────────────────────────────────────────────────────┘
```

## Structure

- `tofu/` — OpenTofu for Proxmox VM provisioning
- `ansible/` — Talos cluster bootstrap playbook
- `talos/` — Machine config templates (Jinja2) + schematic
- `bootstrap/` — Helmfile bootstrap + Kustomize seed manifests
- `kubernetes/` — Flux-managed apps, components, and cluster config
- `generated/` — Rendered Talos configs + talosconfig
- `.mise/` — Tool version management

## Workflow

```bash
# 1. Install tools (managed by mise)
mise install

# 2. Provision VMs on Proxmox
just tofu apply

# 3. Generate Talos configs
just talos generate

# 4. Bootstrap the cluster
just bootstrap

# 5. After bootstrap, Flux takes over — push changes to Git
```

## Versions

- Talos: v1.13.5
- Kubernetes: v1.36.2
- OpenTofu: v1.12.3

## Node Inventory

| VMID | Name         | Role          | LAN IP       | NetBird IP   | CPU | RAM | Disk |
|------|--------------|---------------|--------------|--------------|-----|-----|------|
| 900  | talos-cp-01  | control-plane | 192.168.0.51 | 100.101.0.51 | 2   | 4GB | 10G  |
| 901  | talos-cp-02  | control-plane | 192.168.0.52 | 100.101.0.52 | 2   | 4GB | 10G  |
| 902  | talos-cp-03  | control-plane | 192.168.0.53 | 100.101.0.53 | 2   | 4GB | 10G  |
| 910  | talos-wrk-01 | worker        | 192.168.0.54 | 100.101.0.54 | 2   | 4GB | 10G  |
| 911  | talos-wrk-02 | worker        | 192.168.0.55 | 100.101.0.55 | 2   | 4GB | 10G  |