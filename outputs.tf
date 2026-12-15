# =============================================================================
# outputs.tf: salidas adaptadas a cada ambiente con expresiones condicionales.
# Ninguna salida falla cuando un recurso no existe en ese ambiente.
# =============================================================================

output "ambiente" {
  description = "Ambiente desplegado y prefijo de nombres"
  value = {
    environment = upper(var.environment)
    workspace   = terraform.workspace
    prefijo     = local.prefijo
    prefijo_lb  = local.prefijo_lb
  }
}

output "config_aplicada" {
  description = "Fila del mapa de configuración usada en este ambiente"
  value       = local.config
}

output "ambientes_soportados" {
  description = "Ambientes definidos en el mapa de configuración"
  value       = keys(local.config_por_ambiente)
}

output "red" {
  description = "Resumen de la red derivada del CIDR de la VPC"
  value = {
    vpc_id            = module.vpc.vpc_id
    vpc_cidr          = var.vpc_cidr
    mascara           = cidrnetmask(var.vpc_cidr)
    gateway_vpc       = cidrhost(var.vpc_cidr, 1)
    zonas             = local.zonas
    subredes_publicas = local.subredes_publicas
    subredes_privadas = length(local.subredes_privadas) > 0 ? local.subredes_privadas : ["Sin subredes privadas en ${upper(var.environment)}"]
    subredes_datos    = var.crear_subred_datos ? local.subredes_datos : ["Subredes de datos deshabilitadas (crear_subred_datos = false)"]
  }
}

output "nat_gateway" {
  description = "NAT Gateway (solo prod)"
  value       = length(module.vpc.natgw_ids) > 0 ? module.vpc.natgw_ids[0] : format("NAT deshabilitado en %s", upper(var.environment))
}

output "url_sitio_estatico" {
  description = "URL del sitio estático (muestra el ambiente en mayúsculas)"
  value       = format("http://%s", aws_lb.this["web"].dns_name)
}

output "url_backends" {
  description = "URL del ALB de backends (recargar para ver el balanceo)"
  value       = format("http://%s", aws_lb.this["api"].dns_name)
}

output "backends" {
  description = "Backends creados: nombre => IP privada"
  value       = { for i, s in module.servidor_backend : format("%s-backend-%d", local.prefijo, i + 1) => s.private_ip }
}

output "reglas_admin_activas" {
  description = "Reglas de seguridad que quedaron activas en este ambiente"
  value       = [for r in local.reglas_activas : format("%s: puerto %d desde %s", r.nombre, r.puerto, r.cidr)]
}

output "rds_endpoint" {
  description = "Endpoint de MySQL (host:puerto)"
  value       = aws_db_instance.mysql.endpoint
}

output "rds_conexion" {
  description = "Datos para DBeaver o MySQL Workbench"
  value = {
    host      = aws_db_instance.mysql.address
    puerto    = aws_db_instance.mysql.port
    usuario   = aws_db_instance.mysql.username
    base      = local.nombre_db
    accesible = local.es_dev ? "Si, desde ${local.ip_admin}" : format("No: en %s la base no es pública", upper(var.environment))
  }
}

output "db_password" {
  description = "Contraseña de MySQL (ver con: terraform output -raw db_password)"
  value       = random_password.db.result
  sensitive   = true
}

output "proteccion_datos" {
  description = "Protección y persistencia de RDS en este ambiente"
  value = {
    multi_az            = aws_db_instance.mysql.multi_az
    deletion_protection = aws_db_instance.mysql.deletion_protection
    retencion_backups   = local.retencion_backups
    snapshot_final      = local.crear_snapshot_final ? format("%s-final-%s", local.prefijo, random_id.snapshot.hex) : "Sin snapshot final (dev con conservar_datos = false)"
    restaurado_desde    = coalesce(local.snapshot_restauracion, "ninguno (base nueva)")
  }
}

output "alarma_backends" {
  description = "Alarma de CloudWatch (solo qa y prod)"
  value       = length(aws_cloudwatch_metric_alarm.backends_no_saludables) > 0 ? aws_cloudwatch_metric_alarm.backends_no_saludables[0].alarm_name : format("Alarma deshabilitada en %s", upper(var.environment))
}
