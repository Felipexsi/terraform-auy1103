# Examen AUY1103: guía rápida (cambios sobre la EP3)

## Qué se agregó
| Pide el examen | Dónde está |
|---|---|
| Cuatro ambientes dev, qa, staging, prod | `staging.tfvars`; `staging` en la validación de `environment` y en `config_por_ambiente` (locals.tf) |
| Parametrizar tamaños de instancia | `var.tipo_instancia` (null = estándar del ambiente); `coalesce()` + `lookup()` en locals.tf |
| Parametrizar regiones | `aws_region` en cada .tfvars + validación con `var.regiones_permitidas` |
| Parametrizar políticas de seguridad | `var.reglas_seguridad` (lista de objetos con `optional()`), filtrada por ambiente en locals.tf |
| Backend remoto (IL2.3) | `backend.s3.hcl.example` + `scripts/crear-backend.sh` (no activado por defecto) |

## Comandos del examen
```bash
# 1. Credenciales del Learner Lab en ~/.aws/credentials, luego:
terraform init
terraform validate
terraform plan  -var-file=dev.tfvars
terraform apply -var-file=dev.tfvars

# 2. Ítem II: mismo código, otro ambiente / tamaño / región
terraform plan -var-file=staging.tfvars
terraform plan -var-file=dev.tfvars -var='tipo_instancia=t3.small'
terraform plan -var-file=dev.tfvars -var='aws_region=us-west-2'

# 3. Verificar y limpiar
terraform output
terraform state list
terraform destroy -var-file=dev.tfvars
```

## Ejemplo: cambiar la política de seguridad desde un .tfvars
```hcl
reglas_seguridad = [
  { nombre = "http", destino = "alb", puerto = 80, cidr = "0.0.0.0/0",
    ambientes = ["dev", "qa", "staging", "prod"], descripcion = "HTTP publico" },
  { nombre = "https", destino = "alb", puerto = 443, cidr = "0.0.0.0/0",
    ambientes = ["staging", "prod"], descripcion = "HTTPS publico" },
]
```

## Backend remoto (si el examen lo pide)
1. `./scripts/crear-backend.sh <bucket-unico>`
2. Copiar `backend.s3.hcl.example` a `backend.s3.hcl` y poner el bucket.
3. Agregar `backend "s3" {}` dentro del bloque `terraform {}` de terraform.tf.
4. `terraform init -migrate-state -backend-config=backend.s3.hcl`

## Errores típicos
- `workspace ... no coincide con environment`: ejecutar `terraform workspace select default`.
- Credenciales vencidas (~4 h en el Learner Lab): volver a copiarlas desde "AWS Details".
- Staging y prod no usan IP pública: solo dev se administra por SSH.
