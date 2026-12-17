terraform {
  required_version = ">= 1.7.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }

  # State local: contiene IPs, nombres y la contraseña de administrador.
  # Nunca subir *.tfstate a Git. Para trabajo en equipo, usar backend remoto cifrado.
  backend "local" {}
}

provider "azurerm" {
  features {}
}
