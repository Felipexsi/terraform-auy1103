# Evaluación Parcial 3: un solo código Terraform para dev, qa y prod

Infraestructura como Código I (AUY1103), DuocUC · Felipe González y Simón Lagos

Un único proyecto Terraform despliega la plataforma de la EP2 (sin la rama CDN) en tres ambientes. Los archivos `dev.tfvars`, `qa.tfvars` y `prod.tfvars` solo entregan **el ambiente y la red**; nombres, etiquetas, cantidad y tamaño de servidores, alta disponibilidad, protección y persistencia de datos se derivan en el código con funciones built-in y expresiones condicionales.

Solo **dev** se aplica en el AWS Academy Learner Lab. **qa** y **prod** se demuestran con `terraform plan`.

---

## 1. Arquitectura

```text
                       Internet
                          │
        ┌─────────────────┴──────────────────┐
        ▼                                    ▼
  ALB  ${prefijo}-web                  ALB  ${prefijo}-api          (subredes públicas)
        │                                    │
        ▼                                    ├──► EC2 backend 1 (Docker)
  EC2 sitio estático (Apache)                ├──► EC2 backend 2 (Docker)
  muestra el ambiente con upper()            └──► EC2 backend N   N = lookup(config, ambiente)
                                                     │
                                                     ▼
                                    RDS MySQL 8.0  (subredes de datos si var.crear_subred_datos)
                                    multi_az = es_prod · snapshot final según ambiente
                                                     │ destroy
                                                     ▼
                                    Snapshot final restaurable con var.snapshot_restauracion

  NAT Gateway: solo si local.es_prod  (en prod los servidores van en subredes privadas)
  VPC: var.vpc_cidr · zonas = slice(azs, 0, var.cantidad_zonas) · subredes = cidrsubnet()
```

| Archivo | Contenido |
|---|---|
| `terraform.tf` | Versiones fijadas (`aws ~> 6.0`, `random ~> 3.6`, `http ~> 3.4`) y `default_tags` |
| `variables.tf` | 12 variables tipadas y con `description`; 9 bloques `validation` |
| `locals.tf` | Prefijo, etiquetas, mapa de configuración, red derivada, reglas filtradas |
| `main.tf` | Data sources (AZ, AMI, IP) y módulo VPC del registro (`~> 6.5`) |
| `seguridad.tf` | Security groups con bloques `dynamic` |
| `balanceadores.tf` | Dos ALB con `for_each`, target groups, listeners y registros |
| `servidores.tf` | Sitio estático y backends con el módulo local y `templatefile()` |
| `rds.tf` | MySQL con protección y snapshot condicionados al ambiente |
| `monitoreo.tf` | Alarma de CloudWatch habilitada con `count = condición ? 1 : 0` |
| `outputs.tf` | Salidas que se adaptan al ambiente |
| `modules/servidor/` | Módulo local de instancia EC2 |
| `templates/` | Plantillas de `user_data` |
| `scripts/` | Generación de evidencias, sesión de `console` y empaquetado |

**Restricciones del Learner Lab respetadas:** no se crean roles IAM, la CDN (S3 + CloudFront) quedó fuera, la IP del estudiante se consulta a `checkip.amazonaws.com` y solo dev se aplica.

---

## 2. Variables de entrada

| Variable | Tipo | Dónde se define | Uso |
|---|---|---|---|
| `environment` | string | `*.tfvars` | Ambiente: dev, qa o prod |
| `vpc_cidr` | string | `*.tfvars` | CIDR de la VPC |
| `cantidad_zonas` | number | `*.tfvars` | Zonas de disponibilidad (2 o 3) |
| `crear_subred_datos` | bool | `*.tfvars` | Crea subredes dedicadas para RDS |
| `conservar_datos` | bool | `-var` al ejecutar | Snapshot final en dev |
| `snapshot_restauracion` | string | `-var` al ejecutar | Snapshot desde el cual recrear RDS (null = base nueva) |
| `empresa`, `proyecto` | string | default | Base del prefijo de nombres |
| `integrantes` | list(string) | default | Página web y etiqueta Owner |
| `aws_region`, `asignatura`, `llave_ssh` | string | default | Región, etiqueta y llave `vockey` del lab |

---

## 3. Convención de nombres y etiquetas

```hcl
nombre_base = replace(replace(lower(format("%s %s", empresa, proyecto)), "/[^a-z0-9]+/", "-"), "/^-|-$/", "")
prefijo     = format("%s-%s", nombre_base, environment)                                   # empresa-proyecto-dev
prefijo_lb  = format("%s-%s", replace(substr(nombre_base, 0, 20), "/-+$/", ""), environment)
```

- `lower()` + `replace()` con expresión regular: cualquier espacio, tilde o guion bajo pasa a un solo guion. `"Mi Empresa" + "Proyecto X"` → `mi-empresa-proyecto-x-dev`.
- `substr()` recorta solo la base, nunca el ambiente, para que dev, qa y prod no choquen. El máximo es 20 + `-prod` + `-web` + `-tg` = **32 caracteres**, el límite de ALB y target group. Una postcondition del ALB lo comprueba.

| Recurso | Nombre en dev |
|---|---|
| VPC | `empresa-proyecto-dev-vpc` |
| ALB / target group | `empresa-proyecto-dev-web`, `empresa-proyecto-dev-api-tg` |
| Instancias | `empresa-proyecto-dev-web`, `empresa-proyecto-dev-backend-1` |
| RDS / snapshot | `empresa-proyecto-dev-mysql`, `empresa-proyecto-dev-final-<hex>` |
| Security groups | `empresa-proyecto-dev-alb-sg`, `-servidores-sg`, `-rds-sg` |

**Etiquetas** (`default_tags` del provider, aplicadas también a los recursos del módulo VPC):

| Etiqueta | Función | Valor en dev |
|---|---|---|
| Environment | `upper()` | `DEV` |
| Owner | `title()` + `join()` | `Felipe González` |
| Project / Empresa | `title()` | `Proyecto` / `Empresa` |
| Asignatura | `upper()` | `AUY1103` |
| Criticidad | ternario | `Baja` (`Alta` en prod) |
| Name | `merge()` en el módulo, `format()` en cada recurso | según la tabla anterior |

**No se usan `timestamp()` ni `uuid()`.** El sufijo del snapshot final sale de `random_id`, que se genera una vez por despliegue y queda en el estado: el plan sigue siendo idempotente y cada ciclo destroy/apply produce un snapshot con nombre distinto.

---

## 4. Tabla de funciones built-in

Generada desde el código: las líneas corresponden a los archivos entregados.

| Categoría | Función | Archivo y líneas | Propósito |
|---|---|---|---|
| Cadenas | `lower()` | `locals.tf` 23, 39, 47, 48; `servidores.tf` 21, 22 | Normaliza empresa, proyecto e integrantes a minúsculas |
| Cadenas | `upper()` | `locals.tf` 45, 49; `monitoreo.tf` 12; `outputs.tf` 9, 35, 42, 77, 100; `rds.tf` 83; `servidores.tf` 20, 25, 52 | Etiqueta Environment y ambiente visible en la página (DEV/QA/PROD) |
| Cadenas | `title()` | `locals.tf` 39, 47, 48; `servidores.tf` 21, 22 | Integrantes, Project y Empresa con mayúscula inicial |
| Cadenas | `format()` | `balanceadores.tf` 30, 35, 48, 62, 88; `locals.tf` 23, 28, 33, 116, 154…; `main.tf` 46, 60; `monitoreo.tf` 11, 12; `outputs.tf` 42, 47, 52, 57, 62…; `rds.tf` 20, 26, 34, 63, 71…; `seguridad.tf` 8, 30, 35, 66, 71…; `servidores.tf` 10, 42; `modules/servidor/main.tf` 32 | Arma el prefijo y el nombre de cada recurso |
| Cadenas | `replace()` | `locals.tf` 22, 23, 33, 36 | Reemplaza espacios y tildes por guiones (regex) y quita el guion final del recorte |
| Cadenas | `trimspace()` | `locals.tf` 23, 39, 47, 48, 87…; `main.tf` 46; `servidores.tf` 21, 22; `variables.tf` 23, 34, 45, 99 | Limpia espacios de las entradas y de la respuesta de checkip |
| Cadenas | `substr()` | `locals.tf` 33 | Recorta la base a 20 caracteres para que ALB y target group no superen 32 |
| Cadenas | `join()` | `locals.tf` 46 | Une los integrantes en la etiqueta Owner |
| Cadenas | `split()` | `variables.tf` 65 | Separa IP y prefijo del CIDR en la validación de dirección de red |
| Colecciones | `merge()` | `locals.tf` 57; `modules/servidor/main.tf` 26 | tags_comunes (base + ambiente) y etiqueta Name en el módulo |
| Colecciones | `lookup()` | `locals.tf` 72, 75, 76, 77 | Selecciona la fila del ambiente y cada valor con valor por defecto |
| Colecciones | `keys()` | `outputs.tf` 23 | Lista de ambientes soportados (output) |
| Colecciones | `length()` | `balanceadores.tf` 34, 35, 39; `locals.tf` 96; `outputs.tf` 35, 42, 100; `servidores.tf` 46; `variables.tf` 45 | Cuenta zonas, subredes, NAT y alarma en condiciones y outputs |
| Colecciones | `contains()` | `locals.tf` 145; `variables.tf` 12 | Filtra reglas por ambiente (for ... if) y valida environment |
| Colecciones | `slice()` | `locals.tf` 96 | Toma las primeras N zonas de disponibilidad |
| Colecciones | `sort()` | `locals.tf` 92 | Ordena las AZ para que slice sea determinístico |
| Colecciones | `alltrue()` | `variables.tf` 45 | Valida que ningún integrante venga vacío |
| Colecciones | `coalesce()` | `locals.tf` 87; `outputs.tf` 94 | Convierte "" en null (snapshot) y da texto por defecto en outputs |
| Colecciones | `try()` | `locals.tf` 87; `variables.tf` 65 | Captura errores: snapshot vacío y CIDR que no es dirección de red |
| Numéricas | `min()` | `locals.tf` 96 | Evita que slice pida más zonas de las existentes |
| Numéricas | `floor()` | `variables.tf` 76 | Exige que cantidad_zonas sea un entero |
| Red | `cidrsubnet()` | `locals.tf` 100, 104, 107 | Deriva subredes públicas, privadas y de datos desde var.vpc_cidr |
| Red | `cidrhost()` | `main.tf` 46; `outputs.tf` 32; `variables.tf` 55, 65 | Valida el CIDR y calcula el gateway de la VPC |
| Red | `cidrnetmask()` | `outputs.tf` 31 | Máscara de la VPC en el output red |
| Codificación y archivos | `templatefile()` | `servidores.tf` 19, 51 | user_data del sitio estático y de los backends |
| Codificación y archivos | `jsonencode()` | `servidores.tf` 24 | Archivo info.json con metadatos del despliegue |
| Tipos y validación | `can()` | `main.tf` 46; `variables.tf` 23, 34, 55, 60, 99; `modules/servidor/main.tf` 31 | Bloques validation, precondition y postcondition |
| Tipos y validación | `regex()` | `variables.tf` 23, 34, 60, 99; `modules/servidor/main.tf` 31 | Formato de empresa, proyecto, snapshot y prefijo del CIDR |

| Categoría | Mínimo exigido | Usadas |
|---|---|---|
| Cadenas | 5 | 9 |
| Colecciones | 5 | 10 |
| Red | 2 | 3 |
| Codificación y archivos | 1 | 2 |
| Tipos y validación | 1 | 2 |
| Numéricas (extra) | — | 2 |

---

## 5. Matriz de condiciones por ambiente

| Parámetro | dev | qa | prod | Implementación | Archivo |
|---|---|---|---|---|---|
| Backends Docker | 2 | 3 | 4 | `local.config_por_ambiente` + `lookup()` | `locals.tf` |
| Tipo de instancia | t3.micro | t3.micro | t3.small | `lookup(local.config, "tipo_instancia", "t3.micro")` | `locals.tf` |
| Zonas | 2 | 2 | 3 | `slice(sort(azs), 0, var.cantidad_zonas)` + `cidrsubnet()` | `locals.tf` |
| NAT Gateway | No | No | Sí (uno) | `enable_nat_gateway = local.es_prod` en el módulo | `main.tf` |
| Subredes privadas y servidores sin IP pública | No | No | Sí | `local.es_prod ? [...] : []` | `locals.tf` |
| RDS Multi-AZ | No | No | Sí | `local.es_prod ? true : false` | `rds.tf` |
| Retención de backups | 1 | 3 | 7 | `lookup(local.config, "retencion_backups", 1)` | `locals.tf` |
| Snapshot final | Según `conservar_datos` | Sí | Sí | `skip_final_snapshot = !(!local.es_dev \|\| var.conservar_datos)` | `rds.tf`, `locals.tf` |
| `deletion_protection` | false | false | true | `local.es_prod ? true : false` | `rds.tf` |
| Regla SSH 22 desde la IP del estudiante | Sí | No | No | `dynamic` + `for r in ... : r if contains(r.ambientes, var.environment)` | `seguridad.tf`, `locals.tf` |
| MySQL 3306 desde la IP del estudiante y RDS pública | Sí | No | No | misma lista filtrada + `publicly_accessible = local.es_dev` | `seguridad.tf`, `rds.tf` |
| Alarma de backends no saludables | No | Sí | Sí | `count = local.es_dev ? 0 : 1` | `monitoreo.tf` |
| Etiqueta Environment | DEV | QA | PROD | `upper()` | `locals.tf` |

### Recursos, bloques y salidas habilitados por condición

- **Recurso con `count`:** `aws_cloudwatch_metric_alarm.backends_no_saludables` (`count = local.es_dev ? 0 : 1`).
- **Partes del módulo:** NAT Gateway, subredes privadas y subredes de datos se activan con condiciones sobre `local.es_prod` y `var.crear_subred_datos`.
- **Bloques `dynamic`:** reglas de ingreso de los tres security groups, filtradas por ambiente.
- **Salidas sin errores de índice:** `nat_gateway`, `alarma_backends`, `red.subredes_privadas`, `rds_conexion.accesible` y `proteccion_datos.snapshot_final` muestran un texto como `"NAT deshabilitado en DEV"` cuando el recurso no existe.

### `count` frente a `for_each`

| Recurso | Técnica | Por qué |
|---|---|---|
| Backends | `count` | Son idénticos; solo importa cuántos hay |
| ALB, target groups, listeners | `for_each` sobre `{web, api}` | Cada uno tiene identidad propia; con `count`, quitar el `[0]` recrearía el `[1]` |
| Registro de backends en el target group | `for_each` con claves `backend-1`, `backend-2` (expresión `for`) | La clave identifica cada registro |
| Subredes | expresiones `for` + `cidrsubnet()` | El módulo VPC recibe listas ya calculadas |
| Alarma | `count = condición ? 1 : 0` | Activar o desactivar un recurso completo |

---

## 6. Validaciones y salvaguardas

| Tipo | Dónde | Qué comprueba |
|---|---|---|
| validation | `environment` | `contains(["dev","qa","prod"], ...)` |
| validation | `vpc_cidr` (3 bloques) | `can(cidrhost())`; prefijo /16 a /20 con `can(regex())`; que sea dirección de red con `try()` |
| validation | `cantidad_zonas` | Entre 2 y 3 y entero (`floor()`) |
| validation | `empresa`, `proyecto` | Formato con `can(regex())` |
| validation | `integrantes` | Al menos un nombre no vacío (`alltrue()`) |
| validation | `snapshot_restauracion` | null, vacío o identificador válido |
| precondition | `aws_lb.this` | `terraform.workspace` coincide con `var.environment` (o es `default`) |
| precondition | `aws_lb.this` | La región tiene las zonas pedidas |
| precondition | `aws_db_instance.mysql` | qa y prod exigen `crear_subred_datos = true` |
| precondition | `modules/servidor` | prod no usa instancias micro |
| postcondition | `data.aws_ami.ubuntu` | La AMI es `x86_64` |
| postcondition | `data.http.mi_ip` | checkip respondió 200 con una IP válida |
| postcondition | `aws_lb.this` | El nombre no supera 32 caracteres |

### Por qué `lifecycle { prevent_destroy }` no admite variables

Terraform lee los argumentos de `lifecycle` al construir el grafo, **antes** de evaluar variables, locals o datos. Por eso exige un valor literal: `prevent_destroy = local.es_prod` falla con `Variables not allowed` (incidencia 1 de la bitácora). Un `prevent_destroy = true` fijo, además, impediría el `terraform destroy` en dev, que la evaluación exige.

**Reemplazo en prod:** `deletion_protection = local.es_prod ? true : false` en RDS. Es una guarda del lado de AWS: la API rechaza el borrado venga de Terraform o de la consola. Se complementa con el snapshot final y la retención de 7 días, porque bloquear un borrado no es lo mismo que poder recuperar el dato. En dev y qa la protección queda en `false` para poder destruir.

---

## 7. Persistencia de datos (consolidación EP1)

| Paso | Comando o acción |
|---|---|
| 1. Desplegar dev con snapshot final activo | `terraform apply -var-file=dev.tfvars -var conservar_datos=true` |
| 2. Insertar un registro | DBeaver o Workbench con `terraform output rds_conexion` y `terraform output -raw db_password` |
| 3. Anotar el snapshot que se creará | `terraform output proteccion_datos` |
| 4. Destruir | `terraform destroy -var-file=dev.tfvars -var conservar_datos=true` |
| 5. Verificar el snapshot | Consola RDS → Snapshots, o `aws rds describe-db-snapshots --snapshot-type manual` |
| 6. Restaurar | `terraform apply -var-file=dev.tfvars -var conservar_datos=true -var snapshot_restauracion=<id>` |
| 7. Verificar el registro | `SELECT` en DBeaver con la **nueva** contraseña (`terraform output -raw db_password`) |

SQL de prueba:

```sql
CREATE TABLE evidencia (id INT AUTO_INCREMENT PRIMARY KEY, detalle VARCHAR(100), creado TIMESTAMP DEFAULT CURRENT_TIMESTAMP);
INSERT INTO evidencia (detalle) VALUES ('Registro antes del destroy - EP3');
SELECT * FROM evidencia;
```

Detalles del diseño:

- El `destroy` usa el `skip_final_snapshot` guardado en el estado. Por eso `conservar_datos=true` debe estar aplicado **antes** del destroy (paso 1).
- `snapshot_restauracion` acepta `null` o `""`: `try(coalesce(trimspace(...)), null)` convierte el vacío en null.
- Al restaurar, `db_name` va en null porque MySQL lo trae del snapshot. `ignore_changes = [snapshot_identifier, db_name]` evita que quitar la variable en un apply posterior recree la base.
- El nuevo despliegue genera otro `random_id`, así que el siguiente snapshot final no choca con el anterior.
- Al terminar el laboratorio, borre los snapshots manuales desde la consola de RDS: ocupan almacenamiento del presupuesto.

---

## 8. Comparación de los tres ambientes

Valores esperados (calculados con pruebas sin AWS). Confirme con `./scripts/evidencias.sh planes` y `./scripts/evidencias.sh tabla`.

| Concepto | dev | qa | prod |
|---|---|---|---|
| `Plan: N to add` | 37 | 39 | 55 |
| Backends | 2 × t3.micro | 3 × t3.micro | 4 × t3.small |
| Zonas | 2 | 2 | 3 |
| Subredes públicas / privadas / datos | 2 / 0 / 2 | 2 / 0 / 2 | 3 / 3 / 3 |
| NAT Gateway (+ EIP, tabla y ruta privada) | No | No | Sí |
| Servidores con IP pública | Sí | Sí | No |
| Ruta a Internet en la subred de datos | Sí | No | No |
| RDS Multi-AZ / deletion_protection | No / No | No / No | Sí / Sí |
| Backups / snapshot final | 1 día / opcional | 3 días / sí | 7 días / sí |
| Reglas de administración (22 y 3306) | Sí | No | No |
| Alarma CloudWatch | No | Sí | Sí |

De dev a qa: +1 backend, +1 registro en el target group, +1 alarma y −1 ruta de la subred de datos (37 + 3 − 1 = 39). De qa a prod se suman una zona completa, las subredes privadas y el NAT con su EIP, tabla y ruta.

---

## 9. Análisis del cambio de red en dev

### a) `cantidad_zonas` de 2 a 3

`terraform plan -var-file=dev.tfvars -var cantidad_zonas=3` — resultado obtenido: **Plan: 4 to add, 3 to change, 0 to destroy** (evidencia: `evidencias/plan-zonas-3.txt`).

| Acción | Recursos | Por qué |
|---|---|---|
| `+` crear | `aws_subnet.public[2]`, `aws_subnet.database[2]` y sus 2 `route_table_association` | `slice()` entrega una zona más y la expresión `for` calcula un CIDR más con `cidrsubnet()` |
| `~` en sitio | `aws_lb.this["web"]`, `aws_lb.this["api"]` | El ALB acepta agregar subredes sin recrearse |
| `~` en sitio | `aws_db_subnet_group.this` | La lista de subredes se puede modificar |
| sin cambio | VPC, backends, RDS, security groups | Los CIDR existentes no cambian (índices 0 y 1); los 2 backends siguen en las subredes 0 y 1 (`count.index % length`) |

### b) `vpc_cidr` de 10.10.0.0/16 a 10.11.0.0/16

`terraform plan -var-file=dev.tfvars -var vpc_cidr=10.11.0.0/16` — resultado obtenido: **Plan: 33 to add, 2 to change, 33 to destroy** (evidencia: `evidencias/plan-cidr-11.txt`). 33 recursos se recrean (`-/+`) y solo 2 cambian en sitio.

| Acción | Recursos | Por qué |
|---|---|---|
| `-/+` | `aws_vpc` | AWS no permite cambiar el CIDR principal de una VPC (`forces replacement`) |
| `-/+` | Subredes, tablas de rutas, asociaciones, recursos `default_*` | Dependen del `vpc_id` y sus CIDR se recalculan con `cidrsubnet()` |
| `-/+` | Security groups y target groups | `vpc_id` obliga a recrearlos |
| `-/+` | Instancias EC2 y sus registros | `subnet_id` obliga a recrearlas |
| `-/+` | ALB, listeners, DB subnet group y RDS | El plan los marca como *will be replaced due to changes in replace_triggered_by* (`replace_triggered_by = [terraform_data.vpc_actual]`): un ALB o una base no pueden "moverse" de VPC, aunque sin esto el plan los mostraría como `~` y el apply fallaría en AWS |
| `~` (los únicos 2) | `aws_internet_gateway`, `terraform_data.vpc_actual` | El IGW se desconecta y se vuelve a conectar; el rastreador registra el nuevo `vpc_id` |
| sin cambio | `random_password`, `random_id` | No dependen de la red |

**Conclusión:** `vpc_cidr` es una decisión del día cero. Cambiarlo recrea toda la plataforma, incluida la base de datos. En dev, sin `conservar_datos=true`, se perderían los datos; en prod el `deletion_protection` detiene el apply. `cantidad_zonas`, en cambio, se puede ampliar en caliente.

---

## 10. Módulos

### Módulo del registro: `terraform-aws-modules/vpc/aws ~> 6.5`

Todas sus entradas son calculadas: `azs` (`slice`), `public_subnets` / `private_subnets` / `database_subnets` (`for` + `cidrsubnet`), `enable_nat_gateway` (`local.es_prod`), `map_public_ip_on_launch` y la ruta a Internet de la subred de datos. Se consumen sus salidas `vpc_id`, `public_subnets`, `private_subnets`, `database_subnets` y `natgw_ids`. Se usa la versión 6.x porque es la compatible con el provider AWS 6.

### Módulo local: `./modules/servidor`

Estandariza una instancia EC2 (IMDSv2 obligatorio, disco gp3 cifrado, etiqueta Name con `merge()`) y aplica la regla "prod no usa micro" como precondition.

| Entrada | Tipo | Descripción |
|---|---|---|
| `nombre` | string | Etiqueta Name |
| `ambiente` | string | Para la precondition de tamaño |
| `ami`, `instance_type`, `subnet_id` | string | Imagen, tamaño y subred (todas calculadas en el raíz) |
| `security_group_ids` | list(string) | Security groups |
| `asociar_ip_publica` | bool | `true` en dev y qa, `false` en prod |
| `key_name` | string | `vockey` solo en dev; null en el resto |
| `user_data` | string | Script ya renderizado con `templatefile()` |
| `iam_instance_profile` | string | null (el Learner Lab no permite crear roles) |
| `tags` | map(string) | Etiquetas propias del servidor |

| Salida | Uso en el raíz |
|---|---|
| `id` | Registro en los target groups |
| `private_ip` | Output `backends` |
| `public_ip`, `availability_zone` | Diagnóstico |

Se llama dos veces: `servidor_estatico` (una instancia) y `servidor_backend` (con `count`).

---

## 11. Cómo ejecutarlo en el Learner Lab

```bash
# 0. Credenciales del lab (vencen cada ~4 h)
cat > ~/.aws/credentials << 'EOF'
[default]
aws_access_key_id=...
aws_secret_access_key=...
aws_session_token=...
EOF

# 1. Inicializar (descarga providers y el módulo VPC 6.x)
terraform init
terraform fmt -check -recursive && terraform validate

# 2. dev en su propio workspace
terraform workspace new dev
terraform plan  -var-file=dev.tfvars -out=dev.tfplan
terraform apply dev.tfplan
terraform output

# 3. Validar: url_sitio_estatico (ambiente DEV), url_backends (recargar: cambia el servidor), DBeaver a rds_conexion

# 4. Planes de qa y prod (cada uno en su workspace, sin apply)
./scripts/evidencias.sh planes
./scripts/evidencias.sh tabla

# 5. Estado, salidas y consola
./scripts/evidencias.sh estado
./scripts/evidencias.sh console

# 6. Idempotencia
terraform plan -var-file=dev.tfvars      # debe decir "No changes"

# 7. Cierre
terraform destroy -var-file=dev.tfvars   # "Destroy complete!"
./scripts/empaquetar.sh
```

Notas:

- El `.terraform.lock.hcl` es el de la EP2 (mismas restricciones de providers). Si `init` reclama por el lock, ejecute `terraform init -upgrade`.
- Workspaces: cada ambiente tiene su propio estado (`terraform.tfstate.d/<ambiente>`), por eso el plan de prod muestra todo lo que crearía y no un reemplazo de dev. La precondition del ALB detiene un plan si el workspace no coincide con el ambiente.
- Si el lab no tiene la llave `vockey`, use `-var llave_ssh=<otra>`.

---

## 12. Entrega

`./scripts/empaquetar.sh` crea el `.zip` con los `.tf`, `modules/`, `templates/`, los tres `.tfvars`, `.terraform.lock.hcl`, `.gitignore`, este README, la bitácora y las evidencias. **No incluye** `terraform.tfstate` (guarda la contraseña de RDS en texto plano) ni credenciales de AWS, y al final lo comprueba.
