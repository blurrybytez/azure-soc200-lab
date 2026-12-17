#!/usr/bin/env bash
# Deallocate (no solo "stop": deallocate corta el cobro de cómputo).
# Sin argumentos apaga TODAS las VMs del resource group.
# Uso: ./scripts/lab-stop.sh [vm ...]
source "$(dirname "$0")/lib.sh"
require_az_login

if [ "$#" -gt 0 ]; then
  vms=("$@")
else
  mapfile -t vms < <(azq vm list -g "$LAB_RG" --query "[].name" -o tsv 2>/dev/null || true)
fi

if [ "${#vms[@]}" -eq 0 ]; then
  echo "No hay VMs en $LAB_RG."
  exit 0
fi

for vm in "${vms[@]}"; do
  if ! vm_exists "$vm"; then
    echo "· $vm no existe en $LAB_RG, se omite"
    continue
  fi
  state="$(vm_power "$vm")"
  if [ "$state" = "VM deallocated" ]; then
    echo "· $vm ya está deallocated"
    continue
  fi
  echo "· Deallocating $vm..."
  azq vm deallocate -g "$LAB_RG" -n "$vm" -o none
done

echo
echo "Estado final:"
for vm in "${vms[@]}"; do
  vm_exists "$vm" && printf "  %-16s %s\n" "$vm" "$(vm_power "$vm")"
done
echo "Los discos administrados siguen existiendo (cobro mensual). Para eliminarlos: CONFIRM=YES ./scripts/lab-destroy.sh"
