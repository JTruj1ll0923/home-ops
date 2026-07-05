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

  cpu {
    cores   = var.vm_cpu_cores
    sockets = 1
  }
  memory  = var.vm_memory_mb

  # Main disk
  disk {
    slot     = "scsi0"
    size     = "${var.vm_disk_gb}G"
    type     = "disk"
    storage  = var.storage_pool
    discard  = true
    iothread = true
  }

  # Talos installer ISO
  disk {
    slot    = "ide2"
    type    = "cdrom"
    file_id = "local:iso/talos-metal-amd64.iso"
  }

  # NIC 0: LAN (vmbr0) — K8s API, pod/service traffic
  network {
    id     = 0
    bridge = var.network_bridge
    model  = "virtio"
  }

  # NIC 1: NetBird (vmbr2) — encrypted mesh access
  network {
    id     = 1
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

  cpu {
    cores   = var.vm_cpu_cores
    sockets = 1
  }
  memory  = var.vm_memory_mb

  disk {
    slot     = "scsi0"
    size     = "${var.vm_disk_gb}G"
    type     = "disk"
    storage  = var.storage_pool
    discard  = true
    iothread = true
  }

  # Talos installer ISO
  disk {
    slot    = "ide2"
    type    = "cdrom"
    file_id = "local:iso/talos-metal-amd64.iso"
  }

  # NIC 0: LAN (vmbr0)
  network {
    id     = 0
    bridge = var.network_bridge
    model  = "virtio"
  }

  # NIC 1: NetBird (vmbr2)
  network {
    id     = 1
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