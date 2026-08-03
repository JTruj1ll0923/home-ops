# -------------------------------------------------------------------
# Control-plane VMs
# -------------------------------------------------------------------
resource "proxmox_vm_qemu" "control_plane" {
  depends_on = [null_resource.download_iso]

  count = var.control_plane_count

  name        = local.cp_names[count.index]
  target_node = var.proxmox_node
  vmid        = local.cp_vmids[count.index]
  agent       = 0
  bios        = "ovmf"
  boot        = "cdn"
  os_type      = "l26"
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
    slot = "ide2"
    type = "cdrom"
    iso  = "local:iso/metal-amd64.iso"
  }

  # NIC 0: LAN (vmbr0) — K8s API, pod/service traffic
  network {
    id     = 0
    bridge = var.network_bridge
    model  = "virtio"
    macaddr = local.cp_lan_macs[count.index]
  }

  ipconfig0 = "${local.cp_ips[count.index]}/22,192.168.0.1"

  lifecycle {
    ignore_changes = [
      boot,
    ]
  }
}

# -------------------------------------------------------------------
# Post-install: switch boot order to SCSI-first after Talos installs
# -------------------------------------------------------------------
resource "null_resource" "post_install_boot_order" {
  depends_on = [proxmox_vm_qemu.control_plane]

  for_each = { for i, vm in proxmox_vm_qemu.control_plane : "${vm.name}-${vm.vmid}" => vm }

  provisioner "remote-exec" {
    inline = [
      "echo Setting boot order to scsi0 for VM ${each.value.vmid}...",
      "qm set ${each.value.vmid} -boot order=scsi0",
    ]

    connection {
      host             = "pve"
      user             = "root"
      type             = "ssh"
      private_key      = "${pathexpand("~/.ssh/Justin-Trujillo")}"
    }
  }
}

# -------------------------------------------------------------------
# Worker VMs
# -------------------------------------------------------------------
resource "proxmox_vm_qemu" "worker" {
  depends_on = [null_resource.download_iso]

  count = var.worker_count

  name        = local.wrk_names[count.index]
  target_node = var.proxmox_node
  vmid        = local.wrk_vmids[count.index]
  agent       = 0
  bios        = "ovmf"
  boot        = "cdn"
  os_type      = "l26"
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
    slot = "ide2"
    type = "cdrom"
    iso  = "local:iso/metal-amd64.iso"
  }

  # NIC 0: LAN (vmbr0)
  network {
    id     = 0
    bridge = var.network_bridge
    model  = "virtio"
    macaddr = local.wrk_lan_macs[count.index]
  }

  ipconfig0 = "${local.wrk_ips[count.index]}/22,192.168.0.1"

  lifecycle {
    ignore_changes = [
      boot,
    ]
  }
}

# -------------------------------------------------------------------
# Post-install: switch worker boot order to SCSI-first after Talos installs
# -------------------------------------------------------------------
resource "null_resource" "post_install_worker_boot_order" {
  depends_on = [proxmox_vm_qemu.worker]

  for_each = { for i, vm in proxmox_vm_qemu.worker : "${vm.name}-${vm.vmid}" => vm }

  provisioner "remote-exec" {
    inline = [
      "echo Setting boot order to scsi0 for VM ${each.value.vmid}...",
      "qm set ${each.value.vmid} -boot order=scsi0",
    ]

    connection {
      host             = "pve"
      user             = "root"
      type             = "ssh"
      private_key      = "${pathexpand("~/.ssh/Justin-Trujillo")}"
    }
  }
}