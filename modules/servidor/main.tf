# =============================================================================
# Módulo local "servidor": una instancia EC2 estandarizada.
# =============================================================================

resource "aws_instance" "this" {
  ami                         = var.ami
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = var.security_group_ids
  associate_public_ip_address = var.asociar_ip_publica
  key_name                    = var.key_name
  iam_instance_profile        = var.iam_instance_profile

  user_data                   = var.user_data
  user_data_replace_on_change = true

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = merge(var.tags, { Name = var.nombre })

  lifecycle {
    # Estándar de la compañía: producción no usa instancias "micro".
    precondition {
      condition     = var.ambiente != "prod" || !can(regex("micro", var.instance_type))
      error_message = format("La instancia %s es %s: en prod no se permiten instancias micro.", var.nombre, var.instance_type)
    }
  }
}
