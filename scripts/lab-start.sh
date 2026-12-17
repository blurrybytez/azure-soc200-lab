#!/usr/bin/env bash
# Enciende un perfil de sesión del lab y muestra la tarifa estimada por hora.
# Uso: ./scripts/lab-start.sh <siem|dc|win|linux|mixed|ubuntu>
source "$(dirname "$0")/lib.sh"
require_az_login

profile="${1:-}"
if [ -z "$profile" ] || [ -z "${PROFILE[$profile]:-}" ]; then
  echo "Uso: $0 <perfil>" >&2
  echo "Perfiles disponibles:" >&2
  for p in siem dc win linux mixed ubuntu; do
    printf "  %-7s -> %s\n" "$p" "${PROFILE[$p]}" >&2
  done
  exit 1
fi

read -r -a vms <<< "${PROFILE[$profile]}"

for vm in "${vms[@]}"; do
  if ! vm_exists "$vm"; then
    echo "ERROR: la VM $vm no existe en $LAB_RG. ¿Ejecutaste terraform apply?" >&2
    exit 1
  fi
done

total_vcpus=$(( ${#vms[@]} * 2 ))
if [ "$total_vcpus" -gt "$LAB_MAX_VCPUS" ]; then
  echo "ERROR: el perfil $profile requiere $total_vcpus vCPU y el límite es $LAB_MAX_VCPUS." >&2
  exit 1
fi

echo "Perfil '$profile' -> ${vms[*]}"
for vm in "${vms[@]}"; do
  state="$(vm_power "$vm")"
  if [ "$state" = "VM running" ]; then
    echo "· $vm ya está encendida"
  else
    echo "· Encendiendo $vm..."
    azq vm start -g "$LAB_RG" -n "$vm" -o none
  fi
done

rate="$(sum_rates "${vms[@]}")"
echo
printf "%-16s %-17s %-15s %-15s %s\n" "VM" "ROL" "IP PRIVADA" "ACCESO" "USD/H"
for vm in "${vms[@]}"; do
  pub="$(vm_public_ip "$vm")"
  access="${pub:-$(vm_private_ip "$vm") (VPN)}"
  printf "%-16s %-17s %-15s %-15s %s\n" \
    "$vm" "${VM_ROLE[$vm]}" "$(vm_private_ip "$vm")" "$access" "${VM_RATE[$vm]}"
done
echo
echo "Tarifa estimada de esta sesión: \$$rate/h  ·  vCPU encendidos: $total_vcpus/$LAB_MAX_VCPUS"
echo "Acceso: SSH/Kibana por la IP pública del SIEM; resto de VMs por la VPN WireGuard del lab (10.20.x.x)."
echo "Al terminar: ./scripts/lab-stop.sh"
