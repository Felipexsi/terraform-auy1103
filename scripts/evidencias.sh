#!/usr/bin/env bash
# Genera las evidencias de texto de las Etapas 5 y 6 en la carpeta evidencias/.
# Uso (desde la raíz del proyecto, con credenciales del Learner Lab vigentes):
#   ./scripts/evidencias.sh planes    -> plan de dev, qa y prod (cada uno en su workspace)
#   ./scripts/evidencias.sh tabla     -> tabla comparativa a partir de los planes
#   ./scripts/evidencias.sh estado    -> state list, output y show -no-color de dev
#   ./scripts/evidencias.sh console   -> sesión de terraform console con scripts/console.txt
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p evidencias

seleccionar_ws() {
  terraform workspace select "$1" >/dev/null 2>&1 || terraform workspace new "$1" >/dev/null
}

case "${1:-}" in
  planes)
    for amb in dev qa prod; do
      seleccionar_ws "$amb"
      echo ">> terraform plan -var-file=$amb.tfvars (workspace $amb)"
      terraform plan -var-file="$amb.tfvars" -no-color > "evidencias/plan-$amb.txt" 2>&1 || true
      grep -E "^Plan:|No changes|Error" "evidencias/plan-$amb.txt" | head -3
    done
    seleccionar_ws dev
    ;;
  tabla)
    echo "| Ambiente | Resultado del plan | Backends | NAT | Multi-AZ | Alarma |"
    echo "|---|---|---|---|---|---|"
    for amb in dev qa prod; do
      f="evidencias/plan-$amb.txt"
      [ -f "$f" ] || { echo "Falta $f: ejecute primero 'planes'"; exit 1; }
      resumen=$(grep -E "^Plan:|No changes" "$f" | head -1 || true)
      if grep -q "No changes" "$f"; then
        # Ambiente ya aplicado: se lee del estado guardado por 'estado'
        e="evidencias/state-list-$amb.txt"
        [ -f "$e" ] || { echo "Falta $e: ejecute primero 'estado'"; exit 1; }
        backends=$(grep -c "^module.servidor_backend\[[0-9]*\].aws_instance.this$" "$e" || true)
        nat=$(grep -c "aws_nat_gateway" "$e" || true)
        alarma=$(grep -c "aws_cloudwatch_metric_alarm" "$e" || true)
        multiaz="false (ya aplicado)"
        resumen="$resumen (ya desplegado)"
      else
        backends=$(grep -cE "# module.servidor_backend\[[0-9]+\].aws_instance.this will be created" "$f" || true)
        nat=$(grep -cE "# module.vpc.aws_nat_gateway.this\[0\] will be created" "$f" || true)
        alarma=$(grep -cE "# aws_cloudwatch_metric_alarm.backends_no_saludables\[0\] will be created" "$f" || true)
        multiaz=$(grep -E "^[[:space:]]+\+ multi_az[[:space:]]+=" "$f" | head -1 | awk '{print $NF}' || true)
      fi
      echo "| $amb | $resumen | $backends | $nat | ${multiaz:-n/a} | $alarma |"
    done
    ;;
  estado)
    seleccionar_ws dev
    terraform state list > evidencias/state-list-dev.txt
    terraform output -no-color > evidencias/output-dev.txt
    terraform show -no-color > evidencias/show-dev.txt
    echo "Listo: evidencias/state-list-dev.txt, output-dev.txt, show-dev.txt"
    echo "Revise show-dev.txt antes de entregar: no debe incluir la contraseña (aparece como sensitive)."
    ;;
  console)
    seleccionar_ws dev
    salida="evidencias/console-dev.txt"
    : > "$salida"
    while IFS= read -r expr; do
      case "$expr" in ""|\#*) continue ;; esac
      echo "> $expr" | tee -a "$salida"
      echo "$expr" | terraform console -var-file=dev.tfvars 2>&1 | tee -a "$salida"
      echo | tee -a "$salida"
    done < scripts/console.txt
    echo "Sesión guardada en $salida"
    ;;
  *)
    sed -n '2,8p' "$0"
    exit 1
    ;;
esac
