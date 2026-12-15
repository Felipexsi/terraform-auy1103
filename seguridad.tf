# =============================================================================
# seguridad.tf: security groups. Las reglas variables por ambiente se generan
# con bloques dynamic sobre listas filtradas en locals.tf (for ... if).
# =============================================================================

# SG de los dos balanceadores
resource "aws_security_group" "alb" {
  name        = format("%s-alb-sg", local.prefijo)
  description = "Trafico publico hacia los ALB"
  vpc_id      = module.vpc.vpc_id

  dynamic "ingress" {
    for_each = local.reglas_alb
    content {
      description = ingress.value.descripcion
      from_port   = ingress.value.puerto
      to_port     = ingress.value.puerto
      protocol    = "tcp"
      cidr_blocks = [ingress.value.cidr]
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = format("%s-alb-sg", local.prefijo) }
}

# SG de los servidores (sitio estático y backends)
resource "aws_security_group" "servidores" {
  name        = format("%s-servidores-sg", local.prefijo)
  description = "HTTP solo desde los ALB y administracion segun ambiente"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "HTTP desde los ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # Regla de administración (SSH 22): solo existe en dev.
  dynamic "ingress" {
    for_each = local.reglas_servidores
    content {
      description = ingress.value.descripcion
      from_port   = ingress.value.puerto
      to_port     = ingress.value.puerto
      protocol    = "tcp"
      cidr_blocks = [ingress.value.cidr]
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = format("%s-servidores-sg", local.prefijo) }
}

# SG de RDS
resource "aws_security_group" "rds" {
  name        = format("%s-rds-sg", local.prefijo)
  description = "MySQL desde los servidores y administracion segun ambiente"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "MySQL desde los servidores"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.servidores.id]
  }

  # Acceso desde DBeaver o Workbench: solo en dev.
  dynamic "ingress" {
    for_each = local.reglas_rds
    content {
      description = ingress.value.descripcion
      from_port   = ingress.value.puerto
      to_port     = ingress.value.puerto
      protocol    = "tcp"
      cidr_blocks = [ingress.value.cidr]
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = format("%s-rds-sg", local.prefijo) }
}
