# =============================================================================
# Versiones de Terraform y providers (fijadas con ~> y respaldadas por
# .terraform.lock.hcl, que SI se entrega).
# =============================================================================
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }
}

# Las credenciales NO van en el código: se leen de ~/.aws/credentials
# (sesión del AWS Academy Learner Lab).
provider "aws" {
  region = var.aws_region

  # Etiquetas comunes aplicadas a TODOS los recursos del provider,
  # incluidos los que crea el módulo VPC del registro.
  default_tags {
    tags = local.tags_comunes
  }
}
