#!/usr/bin/env bash
# Configuración común de los scripts del Azure SOC-200 Lab.
# Todos verifican el resource group del lab y nunca tocan otros recursos de la suscripción.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LAB_RG="${LAB_RG:-rg-soc200-lab}"
export LAB_LOCATION="${LAB_LOCATION:-northcentralus}"
export LAB_MAX_VCPUS="${LAB_MAX_VCPUS:-6}"
export TF="${TF:-$(command -v terraform || echo "$REPO_DIR/.bin/terraform")}"
export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$(az account show --query id -o tsv 2>/dev/null || true)}"

# Tarifas de lista North Central US en USD/hora (Azure Retail Prices API, 2026-12-17).
# Son una estimación para el guardrail de sesión; la facturación real manda.
declare -A VM_RATE=(
  ["soc200-siem"]="0.0752"
  ["soc200-dc"]="0.0844"
  ["soc200-win"]="0.0844"
)

declare -A VM_ROLE=(
  ["soc200-siem"]="SIEM + Linux target"
  ["soc200-dc"]="DC"
  ["soc200-win"]="Windows endpoint / IIS"
)

# Perfiles de sesión. Cada VM del lab usa 2 vCPU; el límite regional de Azure for
# Students es 6 vCPU, así que nunca puede haber más de 3 VMs encendidas a la vez.
declare -A PROFILE=(
  ["siem"]="soc200-siem"
  ["linux"]="soc200-siem"
  ["dc"]="soc200-dc"
  ["mixed"]="soc200-siem soc200-win"
  ["win"]="soc200-siem soc200-dc soc200-win"
)

azq() { az "$@" --only-show-errors; }

require_az_login() {
  if ! az account show >/dev/null 2>&1; then
    echo "ERROR: no hay sesión de Azure. Ejecutá: az login --tenant <TENANT_ID>" >&2
    exit 1
  fi
  if [ -z "${ARM_SUBSCRIPTION_ID:-}" ]; then
    echo "ERROR: no se pudo determinar la suscripción. Exportá ARM_SUBSCRIPTION_ID." >&2
    exit 1
  fi
}

vm_exists() {
  azq vm show -d -g "$LAB_RG" -n "$1" >/dev/null 2>&1
}

vm_power() {
  local state
  state="$(azq vm get-instance-view -g "$LAB_RG" -n "$1" \
    --query "instanceView.statuses[?starts_with(code,'PowerState/')].displayStatus | [0]" -o tsv 2>/dev/null || true)"
  echo "${state:-Ausente}"
}

vm_public_ip() {
  azq vm show -d -g "$LAB_RG" -n "$1" --query "publicIps" -o tsv 2>/dev/null || true
}

vm_private_ip() {
  azq vm show -d -g "$LAB_RG" -n "$1" --query "privateIps" -o tsv 2>/dev/null || true
}

# IP para conectarse: pública si la VM la tiene (SIEM), privada si va por la VPN del lab.
vm_connect_ip() {
  local pub
  pub="$(vm_public_ip "$1")"
  if [ -n "$pub" ]; then echo "$pub"; else vm_private_ip "$1"; fi
}

sum_rates() {
  local total=0
  for vm in "$@"; do
    total="$(awk -v a="$total" -v b="${VM_RATE[$vm]:-0}" 'BEGIN { printf "%.4f", a + b }')"
  done
  echo "$total"
}

host_public_ip() {
  curl -4 -s --max-time 5 https://ifconfig.me 2>/dev/null || echo "desconocida"
}
