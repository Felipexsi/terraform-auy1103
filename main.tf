# =============================================================================
# main.tf: data sources y red (módulo VPC del registro público)
# =============================================================================

# Zonas de disponibilidad de la región (solo las que no requieren opt-in).
data "aws_availability_zones" "disponibles" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

# AMI de Ubuntu 24.04 (Canonical). Postcondition: debe ser x86_64, porque
# las familias t3 no corren imágenes ARM.
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  lifecycle {
    postcondition {
      condition     = self.architecture == "x86_64"
      error_message = "La AMI obtenida no es x86_64; las instancias t3 no pueden usarla."
    }
  }
}

# IP pública del estudiante, consultada al servicio de AWS checkip.
# Se usa solo en las reglas de administración de dev.
data "http" "mi_ip" {
  url = "https://checkip.amazonaws.com"

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && can(cidrhost(format("%s/32", trimspace(self.response_body)), 0))
      error_message = "No se pudo obtener una IP pública válida desde checkip.amazonaws.com."
    }
  }
}

# -----------------------------------------------------------------------------
# Red: módulo del registro con versión fijada. Todas sus entradas son
# calculadas (zonas, subredes, NAT, rutas de la subred de datos).
# -----------------------------------------------------------------------------
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.5"

  name = format("%s-vpc", local.prefijo)
  cidr = var.vpc_cidr
  azs  = local.zonas

  public_subnets   = local.subredes_publicas
  private_subnets  = local.subredes_privadas
  database_subnets = local.subredes_datos

  # Las instancias de dev y qa reciben IP pública (no hay NAT ahí).
  map_public_ip_on_launch = local.ip_publica

  # NAT Gateway: solo en prod y uno solo (single_nat_gateway).
  enable_nat_gateway = local.es_prod
  single_nat_gateway = true

  # El DB subnet group lo crea rds.tf (para poder elegir subredes).
  create_database_subnet_group = false

  # Tabla de rutas propia para la subred de datos. Solo en dev tiene ruta al
  # Internet Gateway, para conectarse con DBeaver desde la IP del estudiante.
  create_database_subnet_route_table     = var.crear_subred_datos
  create_database_internet_gateway_route = var.crear_subred_datos && local.es_dev

  enable_dns_hostnames = true
  enable_dns_support   = true
}

# -----------------------------------------------------------------------------
# Rastreador de la VPC: si cambia var.vpc_cidr, la VPC se recrea (-/+). Los ALB
# y el DB subnet group no pueden "moverse" a otra VPC (AWS lo rechaza aunque el
# plan lo muestre como cambio en sitio), por eso se fuerza su reemplazo con
# replace_triggered_by apuntando a este recurso.
# -----------------------------------------------------------------------------
resource "terraform_data" "vpc_actual" {
  input = module.vpc.vpc_id
}
