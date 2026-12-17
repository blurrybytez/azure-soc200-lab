variable "location" {
  description = "Región de Azure. West US 2 tiene SKUs B-series disponibles y cuota de 6 vCPU en Azure for Students."
  type        = string
  default     = "westus2"
}

variable "prefix" {
  description = "Prefijo de todos los recursos del lab."
  type        = string
  default     = "soc200"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,12}$", var.prefix))
    error_message = "El prefijo debe empezar con letra minúscula y usar solo minúsculas, números y guiones (2-13 caracteres)."
  }
}

variable "admin_username" {
  description = "Usuario administrador de las VMs (Linux y Windows)."
  type        = string
  default     = "socadmin"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_-]{2,19}$", var.admin_username))
    error_message = "admin_username debe ser un usuario Linux válido (minúsculas, 3-20 caracteres)."
  }
}

variable "admin_password" {
  description = "Contraseña de administrador de las VMs Windows (mínimo 12 caracteres, con mayúscula, minúscula, número y símbolo)."
  type        = string
  sensitive   = true
}

variable "admin_ip_cidr" {
  description = "IP pública desde la que administrás el lab, en formato CIDR (ej: 203.0.113.10/32). Es la única fuente permitida a SSH/RDP/Kibana."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_ip_cidr, 0))
    error_message = "admin_ip_cidr debe ser un CIDR válido, por ejemplo 203.0.113.10/32."
  }
}

variable "ssh_public_key_path" {
  description = "Ruta a la clave pública SSH para las VMs Linux."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "deploy_windows_target" {
  description = "Crear la VM Windows Server miembro (endpoint Windows). Si es false se ahorra su disco."
  type        = bool
  default     = true
}

variable "deploy_linux_target" {
  description = "Crear la VM Ubuntu objetivo (servidor Linux con SSH/Web). Si es false se ahorra su disco."
  type        = bool
  default     = true
}

variable "enable_auto_shutdown" {
  description = "Programar apagado automático diario de las VMs como red de seguridad."
  type        = bool
  default     = true
}

variable "auto_shutdown_time" {
  description = "Hora de apagado automático en formato HHMM (24h)."
  type        = string
  default     = "2330"
}

variable "auto_shutdown_timezone" {
  description = "Zona horaria IANA/Windows para el apagado automático. SA Pacific Standard Time = America/Lima (UTC-5)."
  type        = string
  default     = "SA Pacific Standard Time"
}

variable "alert_email" {
  description = "Email opcional para notificaciones de apagado automático. Vacío = sin notificación."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Etiquetas comunes."
  type        = map(string)
  default = {
    project = "soc200-lab"
    lab     = "azure-soc200"
    autooff = "true"
  }
}
