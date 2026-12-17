#!/usr/bin/env bash
# Despliega (o actualiza) la infraestructura del lab con Terraform.
# Uso: ./scripts/lab-apply.sh [argumentos extra para terraform apply]
source "$(dirname "$0")/lib.sh"
require_az_login

if [ ! -f "$REPO_DIR/infra/terraform.tfvars" ]; then
  echo "ERROR: falta infra/terraform.tfvars. Copiá infra/terraform.tfvars.example y completalo." >&2
  exit 1
fi
if [ ! -x "$TF" ] && ! command -v "$TF" >/dev/null 2>&1; then
  echo "ERROR: terraform no está instalado. Instalalo (>= 1.7) o poné el binario en $REPO_DIR/.bin/terraform." >&2
  exit 1
fi

echo "Suscripción: $(az account show --query '{name:name,id:id}' -o tsv | tr '\t' ' ')"
echo "Aplicando Terraform en $REPO_DIR/infra ..."
"$TF" -chdir="$REPO_DIR/infra" init -input=false
"$TF" -chdir="$REPO_DIR/infra" apply "$@"
echo
echo "Listo. Inventario:"
"$REPO_DIR/scripts/lab-status.sh"
