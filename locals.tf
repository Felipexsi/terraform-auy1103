# =============================================================================
# locals.tf: todo lo que NO llega como variable se deriva aquí con funciones
# built-in y expresiones condicionales. Ningún recurso tiene nombres, CIDR,
# zonas, cantidades ni tamaños escritos a mano.
# =============================================================================

locals {
  # ---------------------------------------------------------------------------
  # 1. Ambiente
  # ---------------------------------------------------------------------------
  es_dev  = var.environment == "dev"
  es_prod = var.environment == "prod"

  # ---------------------------------------------------------------------------
  # 2. Convención de nombres (cadenas)
  #    "Mi Empresa" + "Proyecto X" + "dev" -> "mi-empresa-proyecto-x-dev"
  # ---------------------------------------------------------------------------
  # lower() + format(): une empresa y proyecto en minúsculas.
  # replace() con regex: cualquier carácter que no sea a-z o 0-9 (espacios,
  # tildes, guiones bajos) se reemplaza por un solo guion; luego se quitan
  # los guiones de los extremos.
  nombre_base = replace(
    replace(lower(format("%s %s", trimspace(var.empresa), trimspace(var.proyecto))), "/[^a-z0-9]+/", "-"),
    "/^-|-$/", ""
  )

  # Prefijo único para todos los recursos: empresa-proyecto-ambiente
  prefijo = format("%s-%s", local.nombre_base, var.environment)

  # ALB y target groups admiten máximo 32 caracteres. substr() recorta la
  # base a 20 caracteres (sin dejar guion final) y el ambiente nunca se pierde:
  # 20 + "-prod" (5) + "-web" (4) + "-tg" (3) = 32 como máximo.
  # El largo de la base depende del ambiente (staging es más largo que prod):
  # 24 - length(ambiente) deja siempre 32 caracteres como máximo.
  prefijo_lb = format("%s-%s", replace(substr(local.nombre_base, 0, 24 - length(var.environment)), "/-+$/", ""), var.environment)

  # Nombre de la base de datos MySQL: solo letras, números y guion bajo.
  nombre_db = replace(local.nombre_base, "-", "_")

  # Integrantes con mayúscula inicial: "felipe gonzález" -> "Felipe González"
  integrantes_formateados = [for n in var.integrantes : title(lower(trimspace(n)))]

  # ---------------------------------------------------------------------------
  # 3. Etiquetas comunes (se aplican con default_tags en el provider)
  # ---------------------------------------------------------------------------
  tags_base = {
    Environment = upper(var.environment)
    Owner       = join(" / ", local.integrantes_formateados)
    Project     = title(lower(trimspace(var.proyecto)))
    Empresa     = title(lower(trimspace(var.empresa)))
    Asignatura  = upper(var.asignatura)
    ManagedBy   = "Terraform"
  }

  tags_ambiente = {
    Criticidad = lookup({ prod = "Alta", staging = "Media" }, var.environment, "Baja")
  }

  tags_comunes = merge(local.tags_base, local.tags_ambiente)

  # ---------------------------------------------------------------------------
  # 4. Mapa de configuración por ambiente (estándar de la compañía)
  # ---------------------------------------------------------------------------
  config_por_ambiente = {
    dev     = { backends = 2, tipo_instancia = "t3.micro", retencion_backups = 1 }
    qa      = { backends = 3, tipo_instancia = "t3.micro", retencion_backups = 3 }
    staging = { backends = 3, tipo_instancia = "t3.small", retencion_backups = 5 }
    prod    = { backends = 4, tipo_instancia = "t3.small", retencion_backups = 7 }
  }

  # Valores de respaldo si el ambiente no existiera en el mapa.
  config_defecto = { backends = 1, tipo_instancia = "t3.micro", retencion_backups = 1 }

  # lookup(): selecciona la fila del ambiente.
  config = lookup(local.config_por_ambiente, var.environment, local.config_defecto)

  # lookup() con valor por defecto sobre la fila seleccionada.
  cantidad_backends = lookup(local.config, "backends", 1)
  # Tamaño de instancia: si se entrega var.tipo_instancia (no null) manda ese;
  # si no, se usa el estándar del ambiente. coalesce() devuelve el primer no nulo.
  tipo_instancia = coalesce(var.tipo_instancia, lookup(local.config, "tipo_instancia", "t3.micro"))
  retencion_backups = lookup(local.config, "retencion_backups", 1)

  # ---------------------------------------------------------------------------
  # 5. Protección y persistencia de datos (condiciones)
  # ---------------------------------------------------------------------------
  # Condición compuesta: hay snapshot final si el ambiente NO es dev,
  # o si en dev se pidió conservar_datos = true.
  crear_snapshot_final = !local.es_dev || var.conservar_datos

  # trimspace() + coalesce() dentro de try(): "" o null -> null.
  snapshot_restauracion = try(coalesce(trimspace(var.snapshot_restauracion)), null)

  # ---------------------------------------------------------------------------
  # 6. Red: zonas y subredes derivadas (colecciones + red)
  # ---------------------------------------------------------------------------
  zonas_disponibles = sort(data.aws_availability_zones.disponibles.names)

  # slice(): toma las primeras N zonas. min() evita salirse del rango; si
  # faltaran zonas, la precondition del ALB lo informa con un mensaje claro.
  zonas = slice(local.zonas_disponibles, 0, min(var.cantidad_zonas, length(local.zonas_disponibles)))

  # cidrsubnet(vpc_cidr, 8, n): /16 -> /24. Cada tipo de subred tiene su rango
  # de números (0-9 públicas, 10-19 privadas, 20-29 datos), así nunca se solapan.
  subredes_publicas = [for i, az in local.zonas : cidrsubnet(var.vpc_cidr, 8, i)]

  # Subredes privadas de aplicación: solo en prod (ahí los servidores salen
  # a Internet por el NAT Gateway).
  subredes_privadas = local.es_prod ? [for i, az in local.zonas : cidrsubnet(var.vpc_cidr, 8, i + 10)] : []

  # Subredes de datos: solo si var.crear_subred_datos es true.
  subredes_datos = var.crear_subred_datos ? [for i, az in local.zonas : cidrsubnet(var.vpc_cidr, 8, i + 20)] : []

  # En prod los servidores van en subredes privadas sin IP pública.
  subredes_servidores = local.es_prod ? module.vpc.private_subnets : module.vpc.public_subnets
  ip_publica          = !local.es_prod

  # ---------------------------------------------------------------------------
  # 7. Reglas de seguridad filtradas por ambiente (for ... if contains)
  # ---------------------------------------------------------------------------
  ip_admin = format("%s/32", trimspace(data.http.mi_ip.response_body))

  # La política viene de var.reglas_seguridad (parametrizable por .tfvars).
  # Las reglas sin cidr (null) usan la IP del estudiante.
  reglas_seguridad = [
    for r in var.reglas_seguridad : merge(r, { cidr = coalesce(r.cidr, local.ip_admin) })
  ]

  reglas_activas    = [for r in local.reglas_seguridad : r if contains(r.ambientes, var.environment)]
  reglas_alb        = [for r in local.reglas_activas : r if r.destino == "alb"]
  reglas_servidores = [for r in local.reglas_activas : r if r.destino == "servidores"]
  reglas_rds        = [for r in local.reglas_activas : r if r.destino == "rds"]

  # ---------------------------------------------------------------------------
  # 8. Balanceadores (for_each: cada uno tiene identidad propia)
  # ---------------------------------------------------------------------------
  balanceadores = {
    web = { nombre = format("%s-web", local.prefijo_lb), descripcion = "Sitio estatico" }
    api = { nombre = format("%s-api", local.prefijo_lb), descripcion = "Backends Docker" }
  }
}
