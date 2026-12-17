#!/usr/bin/env bash
# Abre RDP (xfreerdp) a una VM Windows del lab.
# Uso: ./scripts/lab-rdp.sh [dc|win]
source "$(dirname "$0")/lib.sh"
require_az_login

target="${1:-dc}"
case "$target" in
  dc)  vm="soc200-dc" ;;
  win) vm="soc200-win" ;;
  *) echo "Uso: $0 [dc|win]" >&2; exit 1 ;;
esac

if ! vm_exists "$vm"; then
  echo "ERROR: $vm no existe en $LAB_RG." >&2
  exit 1
fi
if [ "$(vm_power "$vm")" != "VM running" ]; then
  echo "ERROR: $vm no está encendida. Ejecutá ./scripts/lab-start.sh <perfil>." >&2
  exit 1
fi

ip="$(vm_connect_ip "$vm")"
user="${LAB_ADMIN_USER:-$("$TF" -chdir="$REPO_DIR/infra" output -raw admin_username 2>/dev/null || echo socadmin)}"
echo "RDP -> $vm ($ip:3389) usuario $user"
echo "Nota: las VMs Windows solo tienen IP privada; requiere la VPN WireGuard del lab conectada."
if command -v xfreerdp >/dev/null 2>&1; then
  exec xfreerdp /v:"$ip" /u:"$user" /size:1600x900 /dynamic-resolution +clipboard /cert:ignore
else
  echo "xfreerdp no está instalado. Instalalo (pacman -S freerdp) o usá otro cliente RDP con:"
  echo "  Host: $ip   Puerto: 3389   Usuario: $user"
fi
