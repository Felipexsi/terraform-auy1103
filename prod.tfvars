# prod: se demuestra con terraform plan (no se aplica en el Learner Lab).
environment        = "prod"
aws_region         = "us-east-1"
vpc_cidr           = "10.30.0.0/16"
cantidad_zonas     = 3
crear_subred_datos = true
