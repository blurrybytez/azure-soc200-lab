#!/usr/bin/env bash
# Estimación de costo de la sesión actual y del uso facturado reciente.
# La API de consumo puede tardar hasta 24 h en reflejar el gasto.
source "$(dirname "$0")/lib.sh"
require_az_login

mapfile -t running < <(azq vm list -g "$LAB_RG" --query "[].name" -o tsv 2>/dev/null || true)
rate=0
active=()
for vm in "${running[@]:-}"; do
  [ -n "$vm" ] || continue
  if [ "$(vm_power "$vm")" = "VM running" ]; then
    active+=("$vm")
    rate="$(awk -v a="$rate" -v b="${VM_RATE[$vm]:-0}" 'BEGIN { printf "%.4f", a + b }')"
  fi
done

echo "=== Sesión actual ==="
if [ "${#active[@]}" -eq 0 ]; then
  echo "No hay VMs encendidas (solo quedan discos administrados)."
else
  echo "VMs encendidas: ${active[*]}"
  echo "Tarifa estimada: \$$rate/h"
  awk -v r="$rate" 'BEGIN {
    printf "  1 h: $%.2f | 2 h: $%.2f | 4 h: $%.2f | 8 h: $%.2f\n", r, r*2, r*4, r*8
  }'
fi

echo
echo "=== Uso facturado (últimos 7 días, puede estar incompleto) ==="
start="$(date -u -d '7 days ago' +%Y-%m-%d)"
end="$(date -u +%Y-%m-%d)"
data="$(az consumption usage list --start-date "$start" --end-date "$end" -o json 2>/dev/null || echo '[]')"
if command -v jq >/dev/null 2>&1; then
  count="$(echo "$data" | jq 'length' 2>/dev/null || echo 0)"
  if [ "$count" = "0" ]; then
    echo "Sin registros de consumo todavía (Azure suele tardar en publicarlos)."
  else
    echo "$data" | jq -r '
      group_by(.meterName)
      | map({meter: .[0].meterName, cost: (map(.pretaxCost // 0) | add), cur: .[0].currency})
      | sort_by(-.cost)[] | "  \(.cost | . * 100 | round / 100) \(.cur)  \(.meter)"'
    echo "$data" | jq -r '[.[].pretaxCost // 0] | add | "  TOTAL: \(. | . * 100 | round / 100)"'
  fi
else
  echo "jq no está instalado; instala jq para ver el resumen."
fi

echo
echo "Guardrails (spending limit, cuota, estado): ./scripts/lab-guardrails.sh"
echo "Recordatorio: discos administrados (~\$14.40/mes con los 3 discos actuales) se cobran aunque las VMs estén apagadas."
echo "Si vas a pausar el estudio más de 1 semana: CONFIRM=YES ./scripts/lab-destroy.sh y luego ./scripts/lab-apply.sh cuando retomes."
