# Bitácora de depuración: EP3 Terraform (AUY1103)

Felipe González y Simón Lagos · Ambiente de pruebas: dev (AWS Academy Learner Lab, us-east-1)

Cada incidencia se provocó a propósito sobre el proyecto real, se diagnosticó con una herramienta de Terraform y se corrigió. Las incidencias 2 y 3 nacen de funciones (`cidrsubnet()` y `lookup()`), como exige la pauta. Las capturas están en `evidencias/capturas/`.

---

## Incidencia 1: valor de variable fuera de lo permitido (validation)

| Campo | Detalle |
|---|---|
| Cómo se provocó | `terraform plan -var-file=dev.tfvars -var="environment=staging"` |
| Mensaje de error | `Error: Invalid value for variable` · `on variables.tf line 7` · `var.environment is "staging"` · `environment debe ser exactamente 'dev', 'qa' o 'prod' (en minúsculas).` |
| Herramienta | `terraform plan` |
| Causa raíz | Todo el código deriva nombres, tamaños y protecciones del valor de `environment`. Un valor no previsto (`staging`) no tiene fila de configuración, así que la variable lo rechaza con un bloque `validation` y la condición `contains(["dev","qa","prod"], var.environment)`. |
| Corrección | No hay que cambiar el código: el error es la protección funcionando. Se usa un valor válido (`dev`, `qa` o `prod`). |
| Evidencia | `evidencias/capturas/incidencia-1-validation.png` |

## Incidencia 2: `cidrsubnet()` fuera de rango

| Campo | Detalle |
|---|---|
| Cómo se provocó | En `locals.tf` línea 107 (`subredes_datos`) se cambió `cidrsubnet(var.vpc_cidr, 8, i + 20)` por `cidrsubnet(var.vpc_cidr, 2, i + 20)` y se ejecutó `terraform plan -var-file=dev.tfvars` |
| Mensaje de error | `Error: Error in function call` · `on locals.tf line 107` · `Call to function "cidrsubnet" failed: prefix extension of 2 does not accommodate a subnet numbered 20.` (y otro igual para el 21, uno por zona) |
| Herramienta | `terraform plan` (muestra la línea y el valor de `var.vpc_cidr`, `10.10.0.0/16`) |
| Causa raíz | Extender un /16 con 2 bits solo permite 4 subredes (índices 0 a 3). El código pide los índices 20 y 21 para las subredes de datos, que quedan fuera de rango. |
| Corrección | Se volvió a 8 bits (`cidrsubnet(var.vpc_cidr, 8, i + 20)`), que da 256 subredes /24. Además, la variable `vpc_cidr` valida que el prefijo sea /16 a /20, para que siempre haya espacio suficiente. Se confirmó con `git diff --stat` (sin cambios) y `terraform plan` (No changes). |
| Evidencia | `evidencias/capturas/incidencia-2-cidrsubnet.png` |

## Incidencia 3: `lookup()` sin valor por defecto

| Campo | Detalle |
|---|---|
| Cómo se provocó | En `locals.tf` línea 75 se cambió `lookup(local.config, "backends", 1)` por `lookup(local.config, "bakends")` (clave mal escrita y sin tercer argumento) y se ejecutó `terraform plan -var-file=dev.tfvars` |
| Mensaje de error | `Error: Invalid function argument` · `on locals.tf line 75` · `local.config is object with 3 attributes` · `Invalid value for "inputMap" parameter: the given object has no attribute "bakends".` |
| Herramienta | `terraform plan` |
| Causa raíz | Sin valor por defecto, `lookup()` falla si la clave no existe. Un error de tipeo, o una fila de ambiente incompleta, rompe el plan completo. |
| Corrección | Todo `lookup()` del proyecto lleva valor por defecto: `lookup(local.config, "backends", 1)`. La fila del ambiente usa además `local.config_defecto`. Se confirmó con `git diff --stat` (sin cambios) y `terraform plan` (No changes). |
| Evidencia | `evidencias/capturas/incidencia-3-lookup.png` |

---

## Incidencias reales durante el laboratorio

### A. Plan con salida distinta tras restaurar (variable omitida)

| Campo | Detalle |
|---|---|
| Cuándo ocurrió | Al ejecutar `terraform plan` en dev sin pasar `snapshot_restauracion` después de restaurar la base |
| Mensaje | `Changes to Outputs: ~ restaurado_desde = "empresa-proyecto-dev-final-13e5e5" -> "ninguno (base nueva)"` |
| Herramienta | `terraform plan` |
| Causa raíz | El output depende de `var.snapshot_restauracion`. Sin esa variable cambia el valor mostrado, aunque la infraestructura real no cambia (`ignore_changes` protege `snapshot_identifier`). |
| Corrección | Pasar siempre `-var="snapshot_restauracion=empresa-proyecto-dev-final-13e5e5"` en los planes posteriores a la restauración. Con eso el plan termina en `No changes`. |

### B. `zsh: command not found: mysql`

| Campo | Detalle |
|---|---|
| Cuándo ocurrió | Al verificar el registro en la RDS restaurada |
| Herramienta | `ls /opt/homebrew/opt/mysql-client/bin/mysql` |
| Causa raíz | El cliente de Homebrew (`mysql-client`) no queda en el PATH por defecto. |
| Corrección | `export PATH="/opt/homebrew/opt/mysql-client/bin:$PATH"` |

### C. `ERROR 1045 Access denied` al conectar a la RDS

| Campo | Detalle |
|---|---|
| Cuándo ocurrió | Primer intento de conexión con el cliente `mysql` tras el primer despliegue |
| Herramienta | `terraform output -raw db_password` |
| Causa raíz | La contraseña se copió con caracteres de más desde la terminal (el `%` del prompt de zsh). |
| Corrección | Pasarla por variable de entorno sin copiarla a mano: `MYSQL_PWD="$(terraform output -raw db_password)" mysql ...` |

---

## Cierre

| Prueba | Comando | Resultado | Evidencia |
|---|---|---|---|
| Persistencia | `SELECT * FROM evidencia;` tras destroy y restauración | Las 2 filas "Registro antes del destroy - EP3" siguen presentes | `evidencias/capturas/persistencia-select.png` |
| Idempotencia | `terraform plan -var-file=dev.tfvars -var="snapshot_restauracion=..."` | `No changes. Your infrastructure matches the configuration.` | `evidencias/capturas/no-changes.png` |
| Destrucción | `terraform destroy -var-file=dev.tfvars -var="snapshot_restauracion=..."` | `Destroy complete!` | `evidencias/capturas/destroy-final.png` |
