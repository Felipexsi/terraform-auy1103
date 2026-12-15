# dev: único ambiente que se aplica en el AWS Academy Learner Lab.
# Solo ambiente y red: todo lo demás se deriva en locals.tf.
environment        = "dev"
aws_region         = "us-east-1"
vpc_cidr           = "10.10.0.0/16"
cantidad_zonas     = 2
crear_subred_datos = true
