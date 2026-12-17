locals {
  rg_name   = "rg-${var.prefix}-lab"
  vnet_cidr = "10.20.0.0/16"

  # Direccionamiento estático para que las reglas de detección y la evidencia sean reproducibles.
  ips = {
    siem   = "10.20.10.10"
    dc     = "10.20.20.10"
    win    = "10.20.20.21"
    ubuntu = "10.20.30.10"
  }
}

# ---------------------------------------------------------------------------
# Red base
# ---------------------------------------------------------------------------
resource "azurerm_resource_group" "lab" {
  name     = local.rg_name
  location = var.location
  tags     = var.tags
}

resource "azurerm_virtual_network" "lab" {
  name                = "vnet-${var.prefix}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  address_space       = [local.vnet_cidr]
  tags                = var.tags
}

resource "azurerm_subnet" "siem" {
  name                 = "snet-siem"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.20.10.0/24"]
}

resource "azurerm_subnet" "win" {
  name                 = "snet-win"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.20.20.0/24"]
}

resource "azurerm_subnet" "linux" {
  name                 = "snet-linux"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.20.30.0/24"]
}

# ---------------------------------------------------------------------------
# NSG: administración solo desde la IP del analista; el tráfico intra-VNet
# queda permitido por la regla por defecto AllowVnetInBound para simular ataques.
# ---------------------------------------------------------------------------
resource "azurerm_network_security_group" "siem" {
  name                = "nsg-${var.prefix}-siem"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  security_rule {
    name                       = "Allow-SSH-Admin"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.admin_ip_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-Kibana-Admin"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "5601"
    source_address_prefix      = var.admin_ip_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-Elastic-Admin"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "9200"
    source_address_prefix      = var.admin_ip_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_security_group" "win" {
  name                = "nsg-${var.prefix}-win"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  security_rule {
    name                       = "Allow-RDP-Admin"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3389"
    source_address_prefix      = var.admin_ip_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-WinRM-Admin"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "5985-5986"
    source_address_prefix      = var.admin_ip_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_security_group" "linux" {
  name                = "nsg-${var.prefix}-linux"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  security_rule {
    name                       = "Allow-SSH-Admin"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.admin_ip_cidr
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-HTTP-Admin"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80-443"
    source_address_prefix      = var.admin_ip_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "siem" {
  subnet_id                 = azurerm_subnet.siem.id
  network_security_group_id = azurerm_network_security_group.siem.id
}

resource "azurerm_subnet_network_security_group_association" "win" {
  subnet_id                 = azurerm_subnet.win.id
  network_security_group_id = azurerm_network_security_group.win.id
}

resource "azurerm_subnet_network_security_group_association" "linux" {
  subnet_id                 = azurerm_subnet.linux.id
  network_security_group_id = azurerm_network_security_group.linux.id
}

# ---------------------------------------------------------------------------
# IPs públicas (necesarias para administrar desde el host local; el NSG limita
# el origen a admin_ip_cidr). Las IPs privadas son estáticas.
# ---------------------------------------------------------------------------
resource "azurerm_public_ip" "siem" {
  name                = "pip-${var.prefix}-siem"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_public_ip" "dc" {
  name                = "pip-${var.prefix}-dc"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_public_ip" "win" {
  count               = var.deploy_windows_target ? 1 : 0
  name                = "pip-${var.prefix}-win"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_public_ip" "ubuntu" {
  count               = var.deploy_linux_target ? 1 : 0
  name                = "pip-${var.prefix}-ubuntu"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

# ---------------------------------------------------------------------------
# NICs
# ---------------------------------------------------------------------------
resource "azurerm_network_interface" "siem" {
  name                = "nic-${var.prefix}-siem"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.siem.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.ips.siem
    public_ip_address_id          = azurerm_public_ip.siem.id
  }
}

resource "azurerm_network_interface" "dc" {
  name                = "nic-${var.prefix}-dc"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  dns_servers = [local.ips.dc]

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.win.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.ips.dc
    public_ip_address_id          = azurerm_public_ip.dc.id
  }
}

resource "azurerm_network_interface" "win" {
  count               = var.deploy_windows_target ? 1 : 0
  name                = "nic-${var.prefix}-win"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  dns_servers = [local.ips.dc]

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.win.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.ips.win
    public_ip_address_id          = azurerm_public_ip.win[0].id
  }
}

resource "azurerm_network_interface" "ubuntu" {
  count               = var.deploy_linux_target ? 1 : 0
  name                = "nic-${var.prefix}-ubuntu"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.linux.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.ips.ubuntu
    public_ip_address_id          = azurerm_public_ip.ubuntu[0].id
  }
}

# ---------------------------------------------------------------------------
# VMs Linux
# ---------------------------------------------------------------------------
resource "azurerm_linux_virtual_machine" "siem" {
  name                            = "${var.prefix}-siem"
  computer_name                   = "${var.prefix}-siem"
  location                        = azurerm_resource_group.lab.location
  resource_group_name             = azurerm_resource_group.lab.name
  size                            = "Standard_B2ps_v2"
  admin_username                  = var.admin_username
  network_interface_ids           = [azurerm_network_interface.siem.id]
  disable_password_authentication = true
  tags                            = merge(var.tags, { role = "siem" })

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 64
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  custom_data = filebase64("${path.module}/cloud-init/siem.yaml")
}

resource "azurerm_linux_virtual_machine" "ubuntu" {
  count                           = var.deploy_linux_target ? 1 : 0
  name                            = "${var.prefix}-ubuntu"
  computer_name                   = "${var.prefix}-ubuntu"
  location                        = azurerm_resource_group.lab.location
  resource_group_name             = azurerm_resource_group.lab.name
  size                            = "Standard_B2pls_v2"
  admin_username                  = var.admin_username
  network_interface_ids           = [azurerm_network_interface.ubuntu[0].id]
  disable_password_authentication = true
  tags                            = merge(var.tags, { role = "linux-target" })

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 32
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  custom_data = filebase64("${path.module}/cloud-init/ubuntu.yaml")
}

# ---------------------------------------------------------------------------
# VMs Windows (Server 2022 con Desktop Experience)
# ---------------------------------------------------------------------------
resource "azurerm_windows_virtual_machine" "dc" {
  name                  = "${var.prefix}-dc"
  computer_name         = "${var.prefix}-dc"
  location              = azurerm_resource_group.lab.location
  resource_group_name   = azurerm_resource_group.lab.name
  size                  = "Standard_B2ps_v2"
  admin_username        = var.admin_username
  admin_password        = var.admin_password
  network_interface_ids = [azurerm_network_interface.dc.id]
  provision_vm_agent    = true
  tags                  = merge(var.tags, { role = "domain-controller" })

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 64
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-datacenter-g2"
    version   = "latest"
  }
}

resource "azurerm_windows_virtual_machine" "win" {
  count                 = var.deploy_windows_target ? 1 : 0
  name                  = "${var.prefix}-win"
  computer_name         = "${var.prefix}-win"
  location              = azurerm_resource_group.lab.location
  resource_group_name   = azurerm_resource_group.lab.name
  size                  = "Standard_B2ps_v2"
  admin_username        = var.admin_username
  admin_password        = var.admin_password
  network_interface_ids = [azurerm_network_interface.win[0].id]
  provision_vm_agent    = true
  tags                  = merge(var.tags, { role = "windows-endpoint" })

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 64
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-datacenter-g2"
    version   = "latest"
  }
}

# ---------------------------------------------------------------------------
# Apagado automático diario (red de seguridad; el control real es lab-stop.sh
# que hace deallocate y corta el cobro de cómputo).
# ---------------------------------------------------------------------------
resource "azurerm_dev_test_global_vm_shutdown_schedule" "siem" {
  count                 = var.enable_auto_shutdown ? 1 : 0
  virtual_machine_id    = azurerm_linux_virtual_machine.siem.id
  location              = azurerm_resource_group.lab.location
  enabled               = true
  daily_recurrence_time = var.auto_shutdown_time
  timezone              = var.auto_shutdown_timezone
  tags                  = var.tags

  notification_settings {
    enabled         = var.alert_email != ""
    email           = var.alert_email != "" ? var.alert_email : null
    time_in_minutes = 30
  }
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "ubuntu" {
  count                 = var.deploy_linux_target && var.enable_auto_shutdown ? 1 : 0
  virtual_machine_id    = azurerm_linux_virtual_machine.ubuntu[0].id
  location              = azurerm_resource_group.lab.location
  enabled               = true
  daily_recurrence_time = var.auto_shutdown_time
  timezone              = var.auto_shutdown_timezone
  tags                  = var.tags

  notification_settings {
    enabled         = var.alert_email != ""
    email           = var.alert_email != "" ? var.alert_email : null
    time_in_minutes = 30
  }
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "dc" {
  count                 = var.enable_auto_shutdown ? 1 : 0
  virtual_machine_id    = azurerm_windows_virtual_machine.dc.id
  location              = azurerm_resource_group.lab.location
  enabled               = true
  daily_recurrence_time = var.auto_shutdown_time
  timezone              = var.auto_shutdown_timezone
  tags                  = var.tags

  notification_settings {
    enabled         = var.alert_email != ""
    email           = var.alert_email != "" ? var.alert_email : null
    time_in_minutes = 30
  }
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "win" {
  count                 = var.deploy_windows_target && var.enable_auto_shutdown ? 1 : 0
  virtual_machine_id    = azurerm_windows_virtual_machine.win[0].id
  location              = azurerm_resource_group.lab.location
  enabled               = true
  daily_recurrence_time = var.auto_shutdown_time
  timezone              = var.auto_shutdown_timezone
  tags                  = var.tags

  notification_settings {
    enabled         = var.alert_email != ""
    email           = var.alert_email != "" ? var.alert_email : null
    time_in_minutes = 30
  }
}
