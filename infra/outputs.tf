output "resource_group" {
  description = "Grupo de recursos del lab."
  value       = azurerm_resource_group.lab.name
}

output "vms" {
  description = "Inventario de VMs con IPs privadas y acceso."
  value = {
    siem = {
      name       = azurerm_linux_virtual_machine.siem.name
      private_ip = azurerm_network_interface.siem.private_ip_address
      public_ip  = azurerm_public_ip.siem.ip_address
      role       = "SIEM (Elastic Stack, Fleet, OSQuery) + gateway WireGuard"
    }
    dc = {
      name       = azurerm_windows_virtual_machine.dc.name
      private_ip = azurerm_network_interface.dc.private_ip_address
      public_ip  = null
      role       = "Domain Controller (lab.local)"
    }
    win = var.deploy_windows_target ? {
      name       = azurerm_windows_virtual_machine.win[0].name
      private_ip = azurerm_network_interface.win[0].private_ip_address
      public_ip  = null
      role       = "Windows endpoint / IIS + WordPress / Office"
    } : null
    ubuntu = var.deploy_linux_target ? {
      name       = azurerm_linux_virtual_machine.ubuntu[0].name
      private_ip = azurerm_network_interface.ubuntu[0].private_ip_address
      public_ip  = null
      role       = "Linux target (Apache/WordPress, MariaDB, SSH, auditd, Snort3)"
    } : null
  }
}

output "siem_public_ip" {
  description = "IP pública del SIEM (SSH, Kibana y endpoint WireGuard UDP 51820)."
  value       = azurerm_public_ip.siem.ip_address
}

output "ssh_siem" {
  description = "Comando SSH al SIEM (desde admin_ip_cidr)."
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.siem.ip_address}"
}

output "ssh_ubuntu" {
  description = "SSH al objetivo Linux a través de la VPN del lab (10.20.30.10)."
  value       = var.deploy_linux_target ? "ssh ${var.admin_username}@10.20.30.10" : null
}

output "rdp_dc" {
  description = "RDP al Domain Controller a través de la VPN del lab."
  value       = "10.20.20.10:3389 (usuario ${var.admin_username})"
}

output "rdp_win" {
  description = "RDP al endpoint Windows a través de la VPN del lab."
  value       = var.deploy_windows_target ? "10.20.20.21:3389 (usuario ${var.admin_username})" : null
}

output "kibana_vpn" {
  description = "URL de Kibana a través de la VPN del lab."
  value       = "http://10.20.10.10:5601"
}

output "admin_ip_cidr" {
  description = "IP de administración permitida en el NSG del SIEM."
  value       = var.admin_ip_cidr
}

output "admin_username" {
  description = "Usuario administrador de las VMs."
  value       = var.admin_username
}
