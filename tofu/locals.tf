locals {
  talos_iso_filename = "amd64-${replace(var.talos_version, "v", "")}-metal.iso"
  talos_iso_url      = "https://github.com/siderolabs/action/raw/main/assets/${local.talos_iso_filename}"
  talos_iso_path     = "/var/lib/vz/template/iso/${local.talos_iso_filename}"

  cp_ips  = [for i in range(var.control_plane_count) : cidrhost("192.168.0.0/22", 21 + i)]
  wrk_ips = [for i in range(var.worker_count) : cidrhost("192.168.0.0/22", 24 + i)]

  cp_names  = [for i in range(var.control_plane_count) : "talos-cp-${format("%02d", i + 1)}"]
  wrk_names = [for i in range(var.worker_count) : "talos-wrk-${format("%02d", i + 1)}"]

  cp_vmids  = [for i in range(var.control_plane_count) : var.vm_base_id + i]
  wrk_vmids = [for i in range(var.worker_count) : var.vm_base_id + 10 + i]

  # Hardcoded MACs: BC:24:11:{IP-octet}:{VMID-digit}:00
  cp_lan_macs  = ["BC:24:11:21:00:01", "BC:24:11:22:00:02", "BC:24:11:23:00:03"]
  wrk_lan_macs = ["BC:24:11:24:00:10", "BC:24:11:25:00:11"]
}

# Download the Talos ISO to Proxmox before creating VMs
resource "null_resource" "download_iso" {
  triggers = {
    iso_url = local.talos_iso_url
  }

  provisioner "remote-exec" {
    inline = [
      "mkdir -p /var/lib/vz/template/iso",
      "test -f ${local.talos_iso_path} || wget -q ${local.talos_iso_url} -O ${local.talos_iso_path}",
    ]

    connection {
      host             = "pve"
      user             = "root"
      type             = "ssh"
      private_key = "${pathexpand("~/.ssh/Justin-Trujillo")}"
    }
  }
}