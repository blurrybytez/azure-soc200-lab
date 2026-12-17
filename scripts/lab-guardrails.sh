#!/usr/bin/env bash
# Verifica los guardrails de gasto: suscripción, spending limit, cuota de vCPU y VMs encendidas.
source "$(dirname "$0")/lib.sh"
require_az_login

sub_name="$(az account show --query name -o tsv 2>/dev/null || true)"
sub_state="$(az account show --query state -o tsv 2>/dev/null || true)"
echo "Suscripción: $sub_name ($ARM_SUBSCRIPTION_ID) · estado: $sub_state"

# Spending limit del perfil de facturación asociado a la suscripción.
acc="$(az billing account list --query "[0].name" -o tsv 2>/dev/null || true)"
if [ -n "$acc" ] && [ "$acc" != "None" ]; then
  profile_id="$(az billing subscription list --account-name "$acc" \
    --query "[?subscriptionId=='$ARM_SUBSCRIPTION_ID']|[0].billingProfileId" -o tsv 2>/dev/null || true)"
  profile_name="${profile_id##*/}"
  if [ -n "$profile_name" ] && [ "$profile_name" != "None" ]; then
    limit="$(az billing profile show --account-name "$acc" --name "$profile_name" \
      --query spendingLimit -o tsv 2>/dev/null || echo "desconocido")"
    echo "Perfil de facturación: $profile_name · spendingLimit: $limit"
    if [ "$limit" = "On" ]; then
      echo "OK: el gasto está limitado al crédito disponible; no debería generarse deuda."
    else
      echo "ATENCIÓN: spendingLimit=$limit. Revisá en el portal antes de encender VMs."
      echo "No pases la suscripción a pay-as-you-go ni agregues método de pago."
    fi
  else
    echo "No se pudo resolver el perfil de facturación (se omite chequeo de spendingLimit)."
  fi
fi

echo
echo "=== Cuota regional de vCPU ($LAB_LOCATION) ==="
az vm list-usage -l "$LAB_LOCATION" \
  --query "[?contains(name.value,'cores') || contains(name.value,'Regional')].{name:name.localizedValue,used:currentValue,limit:limit}" \
  -o table 2>/dev/null || true

echo
echo "=== VMs del lab ==="
mapfile -t vms < <(azq vm list -g "$LAB_RG" --query "[].name" -o tsv 2>/dev/null || true)
if [ "${#vms[@]}" -eq 0 ]; then
  echo "Sin VMs desplegadas en $LAB_RG."
else
  running=0
  for vm in "${vms[@]}"; do
    state="$(vm_power "$vm")"
    printf "  %-16s %s\n" "$vm" "$state"
    [ "$state" = "VM running" ] && running=$((running + 1))
  done
  echo "Encendidas: $running · vCPU en uso: $((running * 2))/$LAB_MAX_VCPUS"
fi

echo
echo "=== Reglas duras ==="
echo "  - Máximo 3 VMs de 2 vCPU encendidas a la vez (límite regional: $LAB_MAX_VCPUS vCPU)."
echo "  - Usá siempre ./scripts/lab-stop.sh (deallocate). 'az vm stop' sigue cobrando cómputo."
echo "  - Pausas de más de una semana: CONFIRM=YES ./scripts/lab-destroy.sh (elimina discos)."
echo "  - No pases la suscripción a pay-as-you-go ni desactives el spending limit."
echo "  - Presupuesto: configurá alertas en Cost Management + Billing → Budgets (avisan, no cortan)."
