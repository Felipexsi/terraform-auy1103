#!/usr/bin/env bash
# Crea el bucket S3 del backend remoto (con versionado) en el Learner Lab.
# Uso: ./scripts/crear-backend.sh tf-state-auy1103-felipe [us-east-1]
set -euo pipefail
BUCKET="${1:?Indique el nombre del bucket}"
REGION="${2:-us-east-1}"
if [ "$REGION" = "us-east-1" ]; then
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION"
else
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
    --create-bucket-configuration LocationConstraint="$REGION"
fi
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled
echo "Bucket $BUCKET listo. Agregue 'backend \"s3\" {}' en terraform.tf y ejecute:"
echo "  terraform init -migrate-state -backend-config=backend.s3.hcl"
