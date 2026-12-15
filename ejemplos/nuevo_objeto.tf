# =============================================================================
# Ejemplo de "incorporar nuevos objetos" (Ítem I, paso 5): un security group
# adicional con una regla de entrada. Es un archivo aparte: se copia a la raíz
# solo cuando se quiere probar (scripts/evidencias-examen.sh nuevo) y se puede
# borrar sin afectar al resto del proyecto.
# (Se evitó S3: el Learner Lab bloquea s3:GetBucketObjectLockConfiguration
# y el provider falla al leer el bucket.)
# =============================================================================

resource "aws_security_group" "objeto_nuevo" {
  name        = format("%s-extra-sg", local.prefijo)
  description = "Objeto nuevo del examen: SG adicional"
  vpc_id      = module.vpc.vpc_id

  tags = { Name = format("%s-extra-sg", local.prefijo), Rol = "Objeto nuevo del examen" }
}

resource "aws_vpc_security_group_ingress_rule" "objeto_nuevo_https" {
  security_group_id = aws_security_group.objeto_nuevo.id
  description       = "HTTPS desde la IP del administrador"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  cidr_ipv4         = local.ip_admin
}

output "objeto_nuevo" {
  description = "Security group agregado como objeto nuevo."
  value = {
    security_group = aws_security_group.objeto_nuevo.id
    nombre         = aws_security_group.objeto_nuevo.name
    regla_https    = aws_vpc_security_group_ingress_rule.objeto_nuevo_https.cidr_ipv4
  }
}
