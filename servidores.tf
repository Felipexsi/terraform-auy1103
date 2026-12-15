# =============================================================================
# servidores.tf: instancias EC2 a través del módulo local ./modules/servidor.
# El user_data se genera con templatefile() y depende del ambiente.
# =============================================================================

# Servidor del sitio estático (Apache)
module "servidor_estatico" {
  source = "./modules/servidor"

  nombre             = format("%s-web", local.prefijo)
  ambiente           = var.environment
  ami                = data.aws_ami.ubuntu.id
  instance_type      = local.tipo_instancia
  subnet_id          = local.subredes_servidores[0]
  security_group_ids = [aws_security_group.servidores.id]
  asociar_ip_publica = local.ip_publica
  key_name           = local.es_dev ? var.llave_ssh : null

  user_data = templatefile("${path.module}/templates/sitio_estatico.sh.tftpl", {
    ambiente    = upper(var.environment)
    empresa     = title(lower(trimspace(var.empresa)))
    proyecto    = title(lower(trimspace(var.proyecto)))
    integrantes = local.integrantes_formateados
    info_json = jsonencode({
      ambiente    = upper(var.environment)
      prefijo     = local.prefijo
      backends    = local.cantidad_backends
      instancia   = local.tipo_instancia
      integrantes = local.integrantes_formateados
    })
  })

  tags = { Rol = "sitio-estatico" }
}

# Backends Docker: son idénticos entre sí, solo importa CUÁNTOS hay, por eso
# count. La cantidad sale de local.config (2 / 3 / 4 según el ambiente).
module "servidor_backend" {
  source = "./modules/servidor"
  count  = local.cantidad_backends

  nombre             = format("%s-backend-%d", local.prefijo, count.index + 1)
  ambiente           = var.environment
  ami                = data.aws_ami.ubuntu.id
  instance_type      = local.tipo_instancia
  subnet_id          = local.subredes_servidores[count.index % length(local.subredes_servidores)]
  security_group_ids = [aws_security_group.servidores.id]
  asociar_ip_publica = local.ip_publica
  key_name           = local.es_dev ? var.llave_ssh : null

  user_data = templatefile("${path.module}/templates/backend.sh.tftpl", {
    ambiente = upper(var.environment)
    numero   = count.index + 1
  })

  tags = { Rol = "backend-docker" }
}
