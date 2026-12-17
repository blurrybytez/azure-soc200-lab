#!/usr/bin/env bash
# Abre SSH a una VM Linux del lab.
# Uso: ./scripts/lab-ssh.sh [siem|ubuntu] [comando...]
source "$(dirname "$0")/lib.sh"
require_az_login

target="${1:-siem}"
if [ "$#" -gt 0 ]; then shift; fi

case "$target" in
  siem)   vm="soc200-siem" ;;
  ubuntu) vm="soc200-ubuntu" ;;
  *) echo "Uso: $0 [siem|ubuntu] [comando...]" >&2; exit 1 ;;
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
echo "Conectando a $vm ($ip) como $user..." >&2
if [ "$vm" = "soc200-ubuntu" ]; then
  echo "Nota: soc200-ubuntu solo tiene IP privada; requiere la VPN WireGuard del lab conectada." >&2
fi
exec ssh -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="${HOME}/.ssh/known_hosts_soc200" \
  "${user}@${ip}" "$@"
