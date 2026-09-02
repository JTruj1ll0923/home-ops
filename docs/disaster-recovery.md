# Talos Cluster Disaster Recovery

Restoring a Talos cluster from etcd backup when the primary site is unavailable.

## Scenario

Primary cluster (3 control plane + 2 workers) at Site A (parents' house) is down. Restore at Site B (home) using etcd backup.

## Prerequisites

- etcd backup file (`etcd-full-*` directory containing `member/snap/db` and `member/wal/`)
- Talos machine configs (`controlplane.yaml`, `worker.yaml`) from the original cluster
- New VMs provisioned at Site B (at minimum 3 control plane nodes)
- Network connectivity between new nodes

## Process

### 1. Provision new VMs

Create 3 control plane VMs (and optionally 2 worker VMs) at the new site. Same specs as originals. Ensure they can reach each other on the local network.

### 2. Prepare the first control plane node

The first control plane node needs the etcd backup mounted before boot:

```bash
# On the host (Proxmox or equivalent)
# Mount the backup as a disk/image to the first CP VM
# The etcd data directory on the VM must contain the backup before Talos starts

# Alternatively, use the Talos init container with etcd restore:
# 1. Start the first CP node normally
# 2. Upload the backup to the node
# 3. Run the restore command
```

### 3. Restore etcd from backup

**Option A: Manual restore (recommended for home lab)**

```bash
# 1. Start the first control plane node WITHOUT joining the cluster
#    (use the machine config with etcd cluster name unchanged)

# 2. Copy the backup to the node
scp -r etcd-full-backup/ root@<first-cp-ip>:/system/backup/

# 3. Run the restore on the first CP node
talosctl etcd recover \
  --nodes <first-cp-ip> \
  --source-dir /system/backup/member \
  --data-dir /var/lib/etcd/member
```

**Option B: Init container restore**

Mount the etcd backup directory as a disk on the first CP VM, then use Talos init container:

```yaml
# In the machine config for the first CP node
machine:
  init:
    enableComponents:
      - etcd
    etcdRecoverFromDisk:
      device: /dev/disk/by-label/etcd-backup
```

### 4. Bring up remaining control plane nodes

After the first CP node is running with restored etcd:

```bash
# Apply the standard control plane config to nodes 2 and 3
talosctl apply-config --nodes <cp2-ip> --file controlplane.yaml
talosctl apply-config --nodes <cp3-ip> --file controlplane.yaml
```

These nodes will join the etcd cluster and synchronize from the first node.

### 5. Verify cluster health

```bash
talosctl get members --nodes <any-cp-ip>
talosctl get mc --nodes <any-cp-ip>

kubectl get nodes
kubectl get cs
```

### 6. Bring up worker nodes

```bash
talosctl apply-config --nodes <worker-ip> --file worker.yaml
```

### 7. Update DNS/external access

Point external services to the new cluster's IPs. If using a floating IP or DNS-based failover, update accordingly.

## Taking a Fresh Snapshot Now (from the workstation)

Standing rule: **take an etcd snapshot before any major change**
(bootstrap, config rollout, member add/remove, CNI swap, Flux seed).
Snapshots are streamed from the node to a local file on the workstation
(`talosctl etcd snapshot <path>` streams the database to `path`), so
running it from `~/home-ops/talos-cluster` lands it in `backups/`:

```bash
cd ~/home-ops/talos-cluster
export TALOSCONFIG=$PWD/talosconfig

# name it for the reason + timestamp:
STAMP=$(date +%Y%m%d-%H%M%S)
/usr/bin/talosctl etcd snapshot --nodes 192.168.0.23 "backups/etcd-${REASON:-snapshot}-${STAMP}.db"
# e.g. REASON=presurgery -> backups/etcd-presurgery-20260827-111653.db
```

Notes:

- Target a **current voter** (any CP works; `.23` is the usual leader).
- The command is read-only on the cluster (a `VARIABLE` snapshot via the
  Talos API) — safe to take at any time, no node changes.
- Verify the file is a real ~6MB+ `.db` (`ls -lh backups/`), then keep it
  **out of git** (`backups/*.db` is git-ignored; files stay on disk).
- Existing history: `backups/etcd-snapshot-20260827-0700.db` is the newest
  regular snapshot; the `presurgery`/`2member` files from 2026-08-27 are the
  rejoin anchors.

## Automated Backup Strategy

### Recommended approach

**etcd snapshot via cron:**

```bash
# Daily etcd snapshot to persistent storage
talosctl etcd snapshot --nodes <cp-ip> /system/var/lib/etcd-backup/snap-$(date +%Y%m%d).db
```

Then copy to remote storage:

```bash
# Sync to remote location (another server, S3, etc.)
rclone sync /path/to/etcd-backups/ remote:talos-cluster-backups/
```

**Using Talos etcd-auto-compaction:**

Enable automatic compaction in the machine config to keep etcd database sizes manageable:

```yaml
cluster:
  controlPlane:
    etcd:
      autoCompactionMode: period
      autoCompactionRetention: "1h"
```

### Backup retention

| Frequency | Retention | Purpose |
|-----------|-----------|---------|
| Hourly | 24h | Recent rollback |
| Daily | 30d | Weekly/monthly rollback |
| Monthly | 12mo | Long-term archive |

### Storage targets

- **Local:** Proxmox backup server / NFS mount
- **Remote:** S3-compatible storage (MinIO, Backblaze B2, etc.)
- **Offsite:** Sync to home location for geographic redundancy

## Rollback Procedure

If a change broke the cluster, roll back to a known-good snapshot:

1. Identify the snapshot to restore from
2. Stop the cluster (drain nodes, scale down if possible)
3. Run `talosctl etcd recover` on the first CP node
4. Restart remaining CP nodes
5. Verify cluster state matches expected point-in-time

## Key Points

- **etcd backup is the single source of truth** — it contains the entire cluster state
- **First CP node is the restoration anchor** — remaining nodes sync from it
- **Backup frequency matters** — more frequent = less data loss on failure
- **Test restores periodically** — an untested backup is no backup at all
- **Store backups offsite** — geographic redundancy for true disaster recovery

## References

- [Talos etcd backup and restore](https://www.talos.dev/latest/reference/configuration/machine/#etcd)
- [etcd snapshot documentation](https://etcd.io/docs/v3.5/op-guide/recovery/)