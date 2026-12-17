#!/usr/bin/env bash
# Inventario, estado de energía, IPs y tarifa estimada de las VMs del lab.
source "$(dirname "$0")/lib.sh"
require_az_login

sub="$(az account show --query '{name:name,id:id}' -o tsv 2>/dev/null | tr '\t' ' ')"
echo "Suscripción: $sub"
echo "Resource group: $LAB_RG ($LAB_LOCATION)"
mapfile -t vms < <(azq vm list -g "$LAB_RG" --query "[].name" -o tsv 2>/dev/null || true)

if [ "${#vms[@]}" -eq 0 ]; then
  echo "No hay VMs desplegadas. ¿Ejecutaste ./scripts/lab-apply.sh?"
else
  printf "%-16s %-17s %-15s %-15s %-15s %s\n" "VM" "ROL" "ESTADO" "IP PRIVADA" "IP PÚBLICA" "USD/H"
  rate=0
  running=0
  for vm in "${vms[@]}"; do
    state="$(vm_power "$vm")"
    printf "%-16s %-17s %-15s %-15s %-15s %s\n" \
      "$vm" "${VM_ROLE[$vm]:-?}" "$state" "$(vm_private_ip "$vm")" "$(vm_public_ip "$vm")" "${VM_RATE[$vm]:-0}"
    if [ "$state" = "VM running" ]; then
      rate="$(awk -v a="$rate" -v b="${VM_RATE[$vm]:-0}" 'BEGIN { printf "%.4f", a + b }')"
      running=$((running + 1))
    fi
  done
  echo
  echo "Encendidas: $running/${#vms[@]} · vCPU en uso: $((running * 2))/$LAB_MAX_VCPUS · costo estimado: \$$rate/h"
fi

echo "IP pública actual del host: $(host_public_ip) (debe coincidir con admin_ip_cidr en infra/terraform.tfvars)"
