#!/usr/bin/env bash
# Guarda en evidencias-examen/ la salida de cada comando del informe.
# Uso (desde la raíz del proyecto, con credenciales del Learner Lab vigentes):
#   ./scripts/evidencias-examen.sh base    # versión, validate, recursos y outputs de dev
#   ./scripts/evidencias-examen.sh nuevo   # agrega un bucket S3 y lo aplica
#   ./scripts/evidencias-examen.sh ii      # planes de staging, tamaño y región
#   ./scripts/evidencias-examen.sh final   # plan final: debe decir "No changes"
set -uo pipefail
cd "$(dirname "$0")/.."
OUT=evidencias-examen
mkdir -p "$OUT"
VACIO="$OUT/estado-vacio.tfstate"   # estado vacío: así el plan de otro ambiente sale limpio
run() { local f="$1"; shift; echo "\$ $*" | tee "$OUT/$f"; "$@" 2>&1 | tee -a "$OUT/$f"; echo; }

case "${1:-}" in
  base)
    run 01-version.txt terraform version
    run 02-validate.txt terraform validate -no-color
    run 03-state-list.txt terraform state list
    echo "Recursos en el estado: $(terraform state list | wc -l)" | tee "$OUT/03-total-recursos.txt"
    run 04-output.txt terraform output -no-color
    ;;
  nuevo)
    cp ejemplos/nuevo_objeto.tf nuevo_objeto.tf
    run 05-plan-nuevo.txt terraform plan -no-color -var-file=dev.tfvars
    run 06-apply-nuevo.txt terraform apply -no-color -auto-approve -var-file=dev.tfvars
    run 07-state-list-nuevo.txt terraform state list
    echo "Recursos en el estado: $(terraform state list | wc -l)" | tee "$OUT/07-total-recursos.txt"
    run 08-output-nuevo.txt terraform output -no-color objeto_nuevo
    ;;
  ii)
    rm -f "$VACIO"
    run 10-plan-staging.txt terraform plan -no-color -state="$VACIO" -var-file=staging.tfvars
    run 11-plan-tipo-instancia.txt terraform plan -no-color -var-file=dev.tfvars -var='tipo_instancia=t3.small'
    run 12-plan-region.txt terraform plan -no-color -state="$VACIO" -var-file=dev.tfvars -var='aws_region=us-west-2'
    run 13-plan-ambiente-invalido.txt terraform plan -no-color -var-file=dev.tfvars -var='environment=produccion'
    run 14-reglas-activas.txt terraform output -no-color reglas_admin_activas
    ;;
  final)
    run 20-plan-final.txt terraform plan -no-color -var-file=dev.tfvars
    ;;
  *)
    echo "Uso: $0 base | nuevo | ii | final"; exit 1 ;;
esac
echo "Listo. Archivos en $OUT/"
