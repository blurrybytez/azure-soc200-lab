#!/usr/bin/env bash
# Destruye TODO el laboratorio (VMs, discos, IPs, red, NSG). Deja de cobrar discos.
# Uso: CONFIRM=YES ./scripts/lab-destroy.sh
source "$(dirname "$0")/lib.sh"
require_az_login

if [ "${CONFIRM:-}" != "YES" ]; then
  echo "Falta CONFIRM=YES. No se borró nada."
  echo "Esto elimina el resource group $LAB_RG completo, incluidos discos y evidencia que no hayas exportado."
  exit 1
fi

echo "Destruyendo $LAB_RG ..."
"$TF" -chdir="$REPO_DIR/infra" destroy -auto-approve
echo "Terraform destroy completado. Verificá en el portal que no queden discos ni IPs huérfanas."
