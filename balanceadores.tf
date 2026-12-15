# =============================================================================
# balanceadores.tf: dos ALB (web = sitio estático, api = backends Docker).
# Se usa for_each porque cada balanceador tiene identidad propia: quitar uno
# no desplaza al otro (con count, borrar el [0] recrearía el [1]).
# =============================================================================

resource "aws_lb" "this" {
  for_each = local.balanceadores

  name               = each.value.nombre
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = module.vpc.public_subnets

  # Los ALB no guardan datos: siempre destruibles. La protección se
  # concentra en RDS (ver rds.tf).
  enable_deletion_protection = false

  tags = { Name = each.value.nombre, Rol = each.value.descripcion }

  lifecycle {
    # Si cambia la VPC, el ALB se recrea (no puede cambiar de VPC).
    replace_triggered_by = [terraform_data.vpc_actual]

    # El estado de cada ambiente debe vivir en su propio workspace.
    # Se admite "default" para quien trabaje solo con -var-file.
    precondition {
      condition     = terraform.workspace == "default" || terraform.workspace == var.environment
      error_message = format("El workspace '%s' no coincide con environment = '%s'. Ejecute: terraform workspace select %s", terraform.workspace, var.environment, var.environment)
    }

    precondition {
      condition     = length(local.zonas) == var.cantidad_zonas
      error_message = format("Se pidieron %d zonas, pero la región solo ofrece %d.", var.cantidad_zonas, length(local.zonas_disponibles))
    }

    postcondition {
      condition     = length(self.name) <= 32
      error_message = "El nombre del ALB supera los 32 caracteres permitidos por AWS."
    }
  }
}

resource "aws_lb_target_group" "this" {
  for_each = local.balanceadores

  name                 = format("%s-tg", each.value.nombre)
  port                 = 80
  protocol             = "HTTP"
  vpc_id               = module.vpc.vpc_id
  deregistration_delay = 30

  health_check {
    path                = "/"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = { Name = format("%s-tg", each.value.nombre) }
}

resource "aws_lb_listener" "this" {
  for_each = local.balanceadores

  load_balancer_arn = aws_lb.this[each.key].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this[each.key].arn
  }
}

# Sitio estático -> ALB web
resource "aws_lb_target_group_attachment" "web" {
  target_group_arn = aws_lb_target_group.this["web"].arn
  target_id        = module.servidor_estatico.id
  port             = 80
}

# Backends -> ALB api. for_each con claves "backend-1", "backend-2", ...
# construidas con una expresión for sobre el módulo iterado con count.
resource "aws_lb_target_group_attachment" "api" {
  for_each = { for i, s in module.servidor_backend : format("backend-%d", i + 1) => s.id }

  target_group_arn = aws_lb_target_group.this["api"].arn
  target_id        = each.value
  port             = 80
}
