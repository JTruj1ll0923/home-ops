output "control_plane_ips" {
  description = "LAN IP addresses of control-plane nodes"
  value       = local.cp_ips
}

output "worker_ips" {
  description = "LAN IP addresses of worker nodes"
  value       = local.wrk_ips
}

output "control_plane_nb_ips" {
  description = "NetBird IP addresses of control-plane nodes"
  value       = local.cp_nb_ips
}

output "worker_nb_ips" {
  description = "NetBird IP addresses of worker nodes"
  value       = local.wrk_nb_ips
}

output "control_plane_names" {
  description = "Names of control-plane VMs"
  value       = local.cp_names
}

output "worker_names" {
  description = "Names of worker VMs"
  value       = local.wrk_names
}

output "all_nodes_json" {
  description = "All nodes as JSON for Ansible inventory"
  value = jsonencode({
    control_plane = {
      for i, ip in local.cp_ips : local.cp_names[i] => {
        ip    = ip
        nb_ip = local.cp_nb_ips[i]
        vmid  = local.cp_vmids[i]
      }
    }
    worker = {
      for i, ip in local.wrk_ips : local.wrk_names[i] => {
        ip    = ip
        nb_ip = local.wrk_nb_ips[i]
        vmid  = local.wrk_vmids[i]
      }
    }
  })
}