# =============================================================================
# rds.tf: RDS MySQL 8.0 con protección y persistencia condicionadas al ambiente.
# =============================================================================

resource "random_password" "db" {
  length           = 16
  special          = true
  override_special = "!#%&*()-_=+[]{}<>:?"
}

# Sufijo estable del snapshot final. No se usa timestamp() ni uuid(): cambian
# en cada plan y romperían la idempotencia. random_id se genera una vez por
# despliegue y queda en el estado, así cada ciclo destroy/apply produce un
# snapshot con nombre distinto y no hay colisión de identificadores.
resource "random_id" "snapshot" {
  byte_length = 3
}

resource "aws_db_subnet_group" "this" {
  name        = format("%s-db-subnets", local.prefijo)
  description = "Subredes de RDS"

  # Subredes de datos si existen; si no (solo permitido en dev), las públicas.
  subnet_ids = var.crear_subred_datos ? module.vpc.database_subnets : module.vpc.public_subnets

  tags = { Name = format("%s-db-subnets", local.prefijo) }

  lifecycle {
    replace_triggered_by = [terraform_data.vpc_actual]
  }
}

resource "aws_db_instance" "mysql" {
  identifier        = format("%s-mysql", local.prefijo)
  engine            = "mysql"
  engine_version    = "8.0"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  storage_type      = "gp2"

  # Al restaurar desde snapshot, MySQL no acepta db_name: lo trae el snapshot.
  db_name  = local.snapshot_restauracion == null ? local.nombre_db : null
  username = "admin"
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  # Solo dev es accesible desde Internet (y solo desde la IP del estudiante,
  # por la regla del security group).
  publicly_accessible = local.es_dev

  # Alta disponibilidad y protección: operador ternario sobre el ambiente.
  multi_az            = local.es_prod ? true : false
  deletion_protection = local.es_prod ? true : false

  # Retención de backups desde el mapa de configuración (1 / 3 / 7 días).
  backup_retention_period  = local.retencion_backups
  delete_automated_backups = true

  # Snapshot final: condición compuesta (ver locals.tf).
  skip_final_snapshot       = !local.crear_snapshot_final
  final_snapshot_identifier = local.crear_snapshot_final ? format("%s-final-%s", local.prefijo, random_id.snapshot.hex) : null
  copy_tags_to_snapshot     = true

  # Restauración: null = base nueva.
  snapshot_identifier = local.snapshot_restauracion

  apply_immediately = true

  tags = { Name = format("%s-mysql", local.prefijo) }

  lifecycle {
    # Una vez restaurada, quitar la variable no debe recrear la base.
    ignore_changes = [snapshot_identifier, db_name]

    # Cambiar de VPC obliga a recrear la base. En prod, deletion_protection
    # hace fallar ese reemplazo: la protección actúa como se espera.
    replace_triggered_by = [terraform_data.vpc_actual]

    precondition {
      condition     = local.es_dev || var.crear_subred_datos
      error_message = format("En %s la base de datos debe ir en subredes de datos: use crear_subred_datos = true.", upper(var.environment))
    }
  }
}
