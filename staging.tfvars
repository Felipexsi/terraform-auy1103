# staging: preproducción. Se demuestra con terraform plan (no se aplica en el Learner Lab).
# Solo ambiente, red y región: tamaños y reglas se derivan en locals.tf
# (o se sobrescriben con tipo_instancia / reglas_seguridad).
environment        = "staging"
aws_region         = "us-east-1"
vpc_cidr           = "10.40.0.0/16"
cantidad_zonas     = 2
crear_subred_datos = true
