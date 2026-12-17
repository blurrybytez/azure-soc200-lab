variable "location" {
  description = "Region de Azure. North Central US esta permitida por la politica de la suscripcion, tiene SKUs B-series x64 disponibles y cuota de 6 vCPU en Azure for Students."
  type        = string
  default     = "northcentralus"
}

variable "prefix" {
  description = "Prefijo de todos los recursos del lab."
  type        = string
  default     = "soc200"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,12}$", var.prefix))
    error_message = "El prefijo debe empezar con letra minuscula y usar solo minusculas, numeros y guiones (2-13 caracteres)."
  }
}

variable "admin_username" {
  description = "Usuario administrador de las VMs (Linux y Windows)."
  type        = string
  default     = "socadmin"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_-]{2,19}$", var.admin_username))
    error_message = "admin_username debe ser un usuario Linux valido (minusculas, 3-20 caracteres)."
  }
}

variable "admin_password" {
  description = "Contrasena de administrador de las VMs Windows (minimo 12 caracteres, con mayuscula, minuscula, numero y simbolo)."
  type        = string
  sensitive   = true
}

variable "admin_ip_cidr" {
  description = "IP publica desde la que se administra el lab, en formato CIDR (ej: 203.0.113.10/32). Es la unica fuente permitida a SSH/Kibana/Elastic/WireGuard en el SIEM."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_ip_cidr, 0))
    error_message = "admin_ip_cidr debe ser un CIDR valido, por ejemplo 203.0.113.10/32."
  }
}

variable "ssh_public_key_path" {
  description = "Ruta a la clave publica SSH para la VM Linux."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "enable_auto_shutdown" {
  description = "Programar apagado automatico diario de las VMs como red de seguridad."
  type        = bool
  default     = true
}

variable "auto_shutdown_time" {
  description = "Hora de apagado automatico en formato HHMM (24h)."
  type        = string
  default     = "2330"
}

variable "auto_shutdown_timezone" {
  description = "Zona horaria para el apagado automatico. SA Pacific Standard Time = America/Lima (UTC-5)."
  type        = string
  default     = "SA Pacific Standard Time"
}

variable "alert_email" {
  description = "Email opcional para notificaciones de apagado automatico. Vacio = sin notificacion."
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
