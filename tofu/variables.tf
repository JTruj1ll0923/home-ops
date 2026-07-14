variable "proxmox_api_url" {
  description = "Proxmox VE API URL (must include /api2/json suffix)"
  type        = string
  default     = "https://pve:8006/api2/json"
}

variable "proxmox_api_token_id" {
  description = "Proxmox API token ID (e.g. root@pam!token-name)"
  type        = string
  sensitive   = true
}

variable "proxmox_api_token_secret" {
  description = "Proxmox API token secret UUID"
  type        = string
  sensitive   = true
}

variable "proxmox_node" {
  description = "Proxmox node name"
  type        = string
  default     = "pve"
}

variable "storage_pool" {
  description = "Proxmox storage pool for VM disks"
  type        = string
  default     = "local-lvm"
}

variable "network_bridge" {
  description = "Proxmox bridge for VM traffic"
  type        = string
  default     = "vmbr0"
}

variable "network_cidr" {
  description = "Network CIDR for VM IPs"
  type        = string
  default     = "192.168.0.0/22"
}

variable "vip_ip" {
  description = "Virtual IP for Talos control-plane HA (used as K8s API endpoint)"
  type        = string
  default     = "192.168.0.50"
}

variable "talos_version" {
  description = "Talos version to deploy"
  type        = string
  default     = "v1.13.5"
}

variable "control_plane_count" {
  description = "Number of control-plane nodes"
  type        = number
  default     = 3
}

variable "worker_count" {
  description = "Number of worker nodes"
  type        = number
  default     = 2
}

variable "vm_cpu_cores" {
  description = "vCPU cores per VM"
  type        = number
  default     = 2
}

variable "vm_memory_mb" {
  description = "Memory per VM in MB"
  type        = number
  default     = 4096
}

variable "vm_disk_gb" {
  description = "Disk size per VM in GB"
  type        = number
  default     = 10
}

variable "vm_base_id" {
  description = "Starting VMID for control-plane nodes (workers start at base_id + 10)"
  type        = number
  default     = 900
}

variable "netbird_management_url" {
  description = "NetBird management server URL"
  type        = string
  default     = "https://netbird.hereti.cc"
}

variable "netbird_setup_key" {
  description = "NetBird setup key for joining new nodes"
  type        = string
  sensitive   = true
  default     = "C93C2DEF-1E72-4518-840E-80F50FC040A7"
}