output "resource_group" {
  description = "Grupo de recursos del lab."
  value       = azurerm_resource_group.lab.name
}

output "vms" {
  description = "Inventario de VMs con IPs pública/privada."
  value = {
    siem = {
      name       = azurerm_linux_virtual_machine.siem.name
      private_ip = azurerm_network_interface.siem.private_ip_address
      public_ip  = azurerm_public_ip.siem.ip_address
      role       = "SIEM (Elastic Stack / Wazuh)"
    }
    dc = {
      name       = azurerm_windows_virtual_machine.dc.name
      private_ip = azurerm_network_interface.dc.private_ip_address
      public_ip  = azurerm_public_ip.dc.ip_address
      role       = "Domain Controller (lab.local)"
    }
    win = var.deploy_windows_target ? {
      name       = azurerm_windows_virtual_machine.win[0].name
      private_ip = azurerm_network_interface.win[0].private_ip_address
      public_ip  = azurerm_public_ip.win[0].ip_address
      role       = "Windows endpoint (Sysmon / auditoría)"
    } : null
    ubuntu = var.deploy_linux_target ? {
      name       = azurerm_linux_virtual_machine.ubuntu[0].name
      private_ip = azurerm_network_interface.ubuntu[0].private_ip_address
      public_ip  = azurerm_public_ip.ubuntu[0].ip_address
      role       = "Linux target (SSH / nginx / auditd)"
    } : null
  }
}

output "ssh_siem" {
  description = "Comando SSH al SIEM."
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.siem.ip_address}"
}

output "ssh_ubuntu" {
  description = "Comando SSH al objetivo Linux (si está desplegado)."
  value       = var.deploy_linux_target ? "ssh ${var.admin_username}@${azurerm_public_ip.ubuntu[0].ip_address}" : null
}

output "rdp_dc" {
  description = "Conexión RDP al Domain Controller."
  value       = "${azurerm_public_ip.dc.ip_address}:3389 (usuario ${var.admin_username})"
}

output "rdp_win" {
  description = "Conexión RDP al endpoint Windows (si está desplegado)."
  value       = var.deploy_windows_target ? "${azurerm_public_ip.win[0].ip_address}:3389 (usuario ${var.admin_username})" : null
}

output "admin_ip_cidr" {
  description = "IP de administración permitida por los NSG."
  value       = var.admin_ip_cidr
}

output "admin_username" {
  description = "Usuario administrador de las VMs."
  value       = var.admin_username
}
