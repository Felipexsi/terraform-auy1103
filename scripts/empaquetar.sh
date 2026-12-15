#!/usr/bin/env bash
# Crea el .zip de entrega SIN estado, SIN credenciales y SIN la carpeta .terraform.
set -euo pipefail
cd "$(dirname "$0")/.."
nombre="${1:-EP3_AUY1103_Felipe_Gonzalez}"
destino="../${nombre}.zip"
rm -f "$destino"
zip -r "$destino" . \
  -x ".terraform/*" "*.tfstate" "*.tfstate.*" "terraform.tfstate.d/*" \
     "*.tfplan" "*.pem" ".aws/*" "credentials" "*.log" ".DS_Store" "*/.DS_Store"
echo
echo "Comprobación de seguridad (no debe aparecer nada):"
unzip -l "$destino" | grep -E "tfstate|\.pem|credentials" || echo "  OK: sin estado ni credenciales"
echo "Archivo creado: $destino"
