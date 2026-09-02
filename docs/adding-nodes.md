# Adding Nodes (LAN and via NetBird)

How to add new nodes to the talos-cluster home cluster — including nodes that
are **not on the home LAN** and join through NetBird.

## Current topology

| Node   | Role          | LAN IP        | NetBird IP     | Notes                    |
|--------|---------------|---------------|----------------|--------------------------|
| k8s-0  | control-plane | 192.168.0.21  | 100.101.x      | etcd member (LAN-pinned) |
| k8s-1  | control-plane | 192.168.0.22  | 100.101.x      | etcd member (LAN-pinned) |
| k8s-2  | control-plane | 192.168.0.23  | 100.101.x      | etcd member (LAN-pinned) |
| k8s-3  | worker        | 192.168.0.24  | 100.101.x      |                          |
| k8s-4  | worker        | 192.168.0.25  | 100.101.x      |                          |

Networks:

- **LAN**: `192.168.0.0/22` (Proxmox host 192.168.0.10, vmbr0) — stable,
  DHCP-assigned, the network etcd is pinned to.
- **NetBird**: `100.101.0.0/16`, **IPAM-assigned by the server**
  (netbird.hereti.cc). IPs can change when a node re-registers or its key is
  rotated. All Talos nodes run the `siderolabs/netbird` system extension with
  the management URL and setup key baked into the image
  (`talos/machineconfig.yaml.j2`), so **any node booted from this image
  joins the NetBird mesh automatically**.

## Adding a worker on the LAN

1. Provision the VM on Proxmox (or add it to `tofu/vms.tf` if managing VMs
   declaratively).
2. Add the node to `talconfig.yaml` (the single source of truth):
   `hostname`, `controlPlane: false`, `ipAddress`, `installDisk: /dev/sda`,
   and the same `schematic.systemExtensions` list as the other nodes.
3. Generate its machine config and apply:
   ```bash
   just talos generate          # renders generated/talos-cluster-<hostname>.yaml
   talosctl apply-config --nodes <new-ip> --file generated/talos-cluster-<hostname>.yaml
   ```
4. Verify: `talosctl get nodes`, then `kubectl get nodes` (Ready within a
   minute; CNI is currently Flannel — see the Cilium-via-Flux plan in
   `disaster-recovery.md` / roadmap notes before assuming pods will schedule
   with full networking).

## Adding a worker outside the LAN (via NetBird)

This is the supported "remote node" path. No Proxmox, no LAN access needed —
just a machine with internet access.

1. **Boot the machine with the same Talos image** used by the existing
   nodes (built from `talconfig.yaml` / `schematic.yaml.j2`). The NetBird
   extension auto-registers the node with netbird.hereti.cc on first boot and
   it gets a `100.101.x.x` address from IPAM.
2. **Apply the worker machine config** from the workstation (or anywhere
   that can reach the node over NetBird):
   ```bash
   talosctl apply-config --nodes <100.101.x.x> --file generated/talos-cluster-<hostname>.yaml
   ```
   The generated worker config's `kubelet.nodeIP.validSubnets` already
   includes both `100.101.0.0/16` and `192.168.0.0/22`, so the node
   advertises whichever IP it has — a remote node advertises its NetBird
   IP, and the K8s API is reachable at the other nodes' NetBird IPs.
3. **Verify**: `kubectl get nodes` shows the new node `Ready` with the
   `100.101.x.x` InternalIP.

### Caveat: NetBird IPs are IPAM-assigned

The address a node gets from IPAM can **change** if the node re-registers
(new key, `nb reset`, management-server-side change). For a *worker* this is
harmless — the kubelet re-advertises on boot and nothing else depends on
that IP. If you want a **stable** address for a remote node (nice to have,
especially for anything you'll reach by IP), reserve one in the NetBird
management server config:

```yaml
# netbird server config (netbird.hereti.cc)
static:
  - address: 100.101.20.9
    user: <the user/device the node registers as>
```

Then the node always comes back with that IP. Decided later — workers don't
need it today.

## Adding a control plane outside the LAN — "door open" (not done yet)

The current design pins **all three etcd members to the LAN**
(`etcd.advertisedSubnets: [192.168.0.0/22]` in `talos/machineconfig.yaml.j2`,
re-injected by `talos/make-apply-configs.sh` because talhelper genconfig
silently drops the field). That's what keeps quorum immune to NetBird churn.
Adding a 4th/5th CP over NetBird is intentionally left as a future option.
When it's wanted:

1. **Reserve a stable NetBird IP** for the new CP (see above). A CP whose
   peer URL drifts on re-register is exactly the failure that broke the
   cluster on 2026-08-27.
2. **Extend `etcd.advertisedSubnets` for the new node only** — e.g. a
   per-node patch adding `100.101.0.0/16` so it advertises the NetBird peer
   URL — while the existing three keep the LAN-only pin. (Don't loosen the
   global pin: the original three nodes must keep resolving each other on
   LAN first, so a flapping NetBird IP can never be preferred.)
3. **Quorum math**: with 5 members the cluster tolerates 2 failures
   (3-voter quorum) instead of 1. The new member joins as a learner and is
   promoted after it catches up (same path as the 2026-08-27 rejoin of
   k8s-0) — no API outage, no bootstrap.
4. Apply, verify `talosctl get members` shows 5/5 with the expected peer
   URLs, take an etcd snapshot (see `disaster-recovery.md`), and update
   `talconfig.yaml` + this doc.

Decisions still to make at that time: which stable IPs, whether the remote
CP is a VM (where?) and which disk it installs to.

## Why etcd is LAN-pinned (the 2026-08-27 failure mode)

Before the fix, `etcd.advertisedSubnets` and `kubelet.nodeIP.validSubnets`
rendered **empty** (the talhelper fork drops both fields from
`talconfig.yaml`-driven generation), so Talos auto-picked the **NetBird
interface** for etcd peer URLs. When the NetBird IPs changed (IPAM
re-assignment), the etcd member table kept dialing the dead IPs: k8s-0 got
stuck in PreVote, `.21:6443` refused connections, and quorum was effectively
1/3 until the surgical rejoin (remove stale member → wipe EPHEMERAL →
auto-rejoin as learner → promote; see the `talos-cluster-ops` skill and
`disaster-recovery.md`).

The fix, now in the templates and enforced by `make-apply-configs.sh`:

- `etcd.advertisedSubnets: [192.168.0.0/22]` — etcd peer URLs are always
  the stable LAN IPs; NetBird becomes the *remote-access* path, not the
  quorum path.
- `kubelet.nodeIP.validSubnets: [100.101.0.0/16, 192.168.0.0/22]` — nodes
  advertise whichever they have, so remote workers still work.

## Verification checklist after adding any node

```bash
talosctl get nodes                      # new node present, Ready
kubectl get nodes                       # Ready, InternalIP as expected
talosctl get members --nodes 192.168.0.23   # etcd: 3/3, all LAN peer URLs (if CP)
talosctl get mc --nodes <new-ip>       # machine config matches the repo
# then: etcd snapshot per disaster-recovery.md, and commit the talconfig.yaml change
```
