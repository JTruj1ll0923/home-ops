terraform {
  required_version = ">= 1.5.0"

  provider_meta "proxmox" {
    version = ">= 2.0.0"
  }

  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = ">= 2.0.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
  }
}

provider "proxmox" {
  pm_tls_insecure = true
  pm_api_url      = var.proxmox_api_url
  pm_user         = "root@pam"
  pm_password     = var.proxmox_password
  pm_otp          = 0
}