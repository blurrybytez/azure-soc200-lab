output "resource_group" {
  description = "Grupo de recursos del lab."
  value       = azurerm_resource_group.lab.name
}

output "vms" {
  description = "Inventario de VMs con IPs privadas y rol."
  value = {
    siem = {
      name       = azurerm_linux_virtual_machine.siem.name
      private_ip = azurerm_network_interface.siem.private_ip_address
      public_ip  = azurerm_public_ip.siem.ip_address
      role       = "SIEM (Elastic) + objetivo Linux (Apache/PHP/MariaDB, SSH, auditd, Snort3) + gateway WireGuard"
    }
    dc = {
      name       = azurerm_windows_virtual_machine.dc.name
      private_ip = azurerm_network_interface.dc.private_ip_address
      public_ip  = null
      role       = "Domain Controller (lab.local)"
    }
    win = {
      name       = azurerm_windows_virtual_machine.win.name
      private_ip = azurerm_network_interface.win.private_ip_address
      public_ip  = null
      role       = "Windows endpoint / IIS / Office / Sysmon"
    }
  }
}

output "siem_public_ip" {
  description = "IP publica del SIEM (SSH, Kibana, Elastic, HTTP y endpoint WireGuard UDP 51820)."
  value       = azurerm_public_ip.siem.ip_address
}

output "ssh_siem" {
  description = "Comando SSH al SIEM (desde admin_ip_cidr)."
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.siem.ip_address}"
}

output "rdp_dc" {
  description = "RDP al Domain Controller a traves de la VPN del lab."
  value       = "10.20.20.10:3389 (usuario ${var.admin_username})"
}

output "rdp_win" {
  description = "RDP al endpoint Windows a traves de la VPN del lab."
  value       = "10.20.20.21:3389 (usuario ${var.admin_username})"
}

output "kibana_vpn" {
  description = "URL de Kibana desde la VPN del lab (tambien accesible por la IP publica del SIEM desde admin_ip_cidr)."
  value       = "http://10.20.10.10:5601"
}

output "admin_ip_cidr" {
  description = "IP de administracion permitida en el NSG del SIEM."
  value       = var.admin_ip_cidr
}

output "admin_username" {
  description = "Usuario administrador de las VMs."
  value       = var.admin_username
}
