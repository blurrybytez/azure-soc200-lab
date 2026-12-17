#!/usr/bin/env bash
# Configuración común de los scripts del Azure SOC-200 Lab.
# Todos verifican el resource group del lab y nunca tocan otros recursos de la suscripción.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LAB_RG="${LAB_RG:-rg-soc200-lab}"
export LAB_LOCATION="${LAB_LOCATION:-westus2}"
export LAB_MAX_VCPUS="${LAB_MAX_VCPUS:-6}"
export TF="${TF:-$(command -v terraform || echo "$REPO_DIR/.bin/terraform")}"
export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$(az account show --query id -o tsv 2>/dev/null || true)}"

# Tarifas de lista West US 2 en USD/hora (Azure Retail Prices API, 2026-12-17).
# Son una estimación para el guardrail de sesión; la facturación real manda.
declare -A VM_RATE=(
  ["soc200-siem"]="0.0672"
  ["soc200-dc"]="0.0764"
  ["soc200-win"]="0.0764"
  ["soc200-ubuntu"]="0.0336"
)

declare -A VM_ROLE=(
  ["soc200-siem"]="SIEM"
  ["soc200-dc"]="DC"
  ["soc200-win"]="Windows / IIS / Office"
  ["soc200-ubuntu"]="Linux / Snort"
)

# Perfiles de sesión. Cada VM del lab usa 2 vCPU; el límite regional de Azure for
# Students es 6 vCPU, así que nunca puede haber más de 3 VMs encendidas a la vez.
declare -A PROFILE=(
  ["siem"]="soc200-siem"
  ["dc"]="soc200-dc"
  ["win"]="soc200-siem soc200-dc soc200-win"
  ["linux"]="soc200-siem soc200-ubuntu"
  ["mixed"]="soc200-siem soc200-win soc200-ubuntu"
  ["ubuntu"]="soc200-ubuntu"
)

azq() { az --only-show-errors "$@"; }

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
