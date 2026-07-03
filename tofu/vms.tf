# -------------------------------------------------------------------
# Control-plane VMs
# -------------------------------------------------------------------
resource "proxmox_vm_qemu" "control_plane" {
  depends_on = [null_resource.download_iso, null_resource.create_netbird_bridge]

  count = var.control_plane_count

  name        = local.cp_names[count.index]
  target_node = var.proxmox_node
  vmid        = local.cp_vmids[count.index]
  agent       = 0
  bios        = "ovmf"
  boot        = "cdn"
  scsihw      = "virtio-scsi-single"

  cores   = var.vm_cpu_cores
  sockets = 1
  cpu     = "host"
  memory  = var.vm_memory_mb

  # Main disk
  disk {
    size     = "${var.vm_disk_gb}G"
    type     = "scsi"
    storage  = var.storage_pool
    discard  = "on"
    iothread = 1
  }

  # Cloud-init CDROM storage
  cloudinit_cdrom_storage = var.storage_pool

  # NIC 0: LAN (vmbr0) — K8s API, pod/service traffic
  network {
    bridge = var.network_bridge
    model  = "virtio"
  }

  # NIC 1: NetBird (vmbr2) — encrypted mesh access
  network {
    bridge = "vmbr2"
    model  = "virtio"
  }

  # Cloud-init IP config on NIC 0 (LAN)
  ipconfig0 = "ip=${local.cp_ips[count.index]}/22,gw=192.168.0.1"

  # Cloud-init user
  ciuser = "talos"

  lifecycle {
    ignore_changes = [
      boot,
    ]
  }
}


# -------------------------------------------------------------------
# Worker VMs
# -------------------------------------------------------------------
resource "proxmox_vm_qemu" "worker" {
  depends_on = [null_resource.download_iso, null_resource.create_netbird_bridge]

  count = var.worker_count

  name        = local.wrk_names[count.index]
  target_node = var.proxmox_node
  vmid        = local.wrk_vmids[count.index]
  agent       = 0
  bios        = "ovmf"
  boot        = "cdn"
  scsihw      = "virtio-scsi-single"

  cores   = var.vm_cpu_cores
  sockets = 1
  cpu     = "host"
  memory  = var.vm_memory_mb

  disk {
    size     = "${var.vm_disk_gb}G"
    type     = "scsi"
    storage  = var.storage_pool
    discard  = "on"
    iothread = 1
  }

  cloudinit_cdrom_storage = var.storage_pool

  # NIC 0: LAN (vmbr0)
  network {
    bridge = var.network_bridge
    model  = "virtio"
  }

  # NIC 1: NetBird (vmbr2)
  network {
    bridge = "vmbr2"
    model  = "virtio"
  }

  ipconfig0 = "ip=${local.wrk_ips[count.index]}/22,gw=192.168.0.1"

  ciuser = "talos"

  lifecycle {
    ignore_changes = [
      boot,
    ]
  }
}