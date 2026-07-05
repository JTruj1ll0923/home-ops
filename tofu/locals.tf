locals {
  talos_iso_filename = "amd64-${replace(var.talos_version, "v", "")}-metal.iso"
  talos_iso_url      = "https://github.com/siderolabs/action/raw/main/assets/${local.talos_iso_filename}"
  talos_iso_path     = "/var/lib/vz/template/iso/${local.talos_iso_filename}"

  cp_ips  = [for i in range(var.control_plane_count) : cidrhost("192.168.0.0/22", 51 + i)]
  wrk_ips = [for i in range(var.worker_count) : cidrhost("192.168.0.0/22", 54 + i)]

  # NetBird IPs on 100.101.0.0/16
  cp_nb_ips  = [for i in range(var.control_plane_count) : cidrhost("100.101.0.0/16", 51 + i)]
  wrk_nb_ips = [for i in range(var.worker_count) : cidrhost("100.101.0.0/16", 54 + i)]

  cp_names  = [for i in range(var.control_plane_count) : "talos-cp-${format("%02d", i + 1)}"]
  wrk_names = [for i in range(var.worker_count) : "talos-wrk-${format("%02d", i + 1)}"]

  cp_vmids  = [for i in range(var.control_plane_count) : var.vm_base_id + i]
  wrk_vmids = [for i in range(var.worker_count) : var.vm_base_id + 10 + i]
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
      private_key_file = "${pathexpand("~/.ssh/Justin-Trujillo")}"
    }
  }
}

# Create vmbr2 bridge on Proxmox for NetBird (attached to wt0)
resource "null_resource" "create_netbird_bridge" {
  provisioner "remote-exec" {
    inline = [
      "grep -q 'auto vmbr2' /etc/network/interfaces || cat >> /etc/network/interfaces <<'EOF'",
      "auto vmbr2",
      "iface vmbr2 inet manual",
      "\tbridge_ports wt0",
      "\tbridge_stp off",
      "\tbridge_fd 0",
      "EOF",
      "systemctl restart networking",
    ]

    connection {
      host             = "pve"
      user             = "root"
      type             = "ssh"
      private_key_file = "${pathexpand("~/.ssh/Justin-Trujillo")}"
    }
  }
}