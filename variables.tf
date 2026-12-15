# =============================================================================
# Variables de entrada
# Regla de la compañía: los archivos .tfvars de cada ambiente solo entregan
# el AMBIENTE y la RED. Todo lo demás se deriva en locals.tf.
# =============================================================================

variable "environment" {
  type        = string
  description = "Ambiente a desplegar: dev, qa, staging o prod. Define tamaños, alta disponibilidad y protección de datos."

  validation {
    condition     = contains(["dev", "qa", "staging", "prod"], var.environment)
    error_message = "environment debe ser exactamente 'dev', 'qa', 'staging' o 'prod' (en minúsculas)."
  }
}

# -----------------------------------------------------------------------------
# Parametrización pedida en el examen (Ítem II)
# -----------------------------------------------------------------------------

variable "tipo_instancia" {
  type        = string
  description = "Tamaño de instancia EC2 (ej. t3.micro). null = usa el tamaño estándar del ambiente definido en locals.tf."
  default     = null

  validation {
    condition     = var.tipo_instancia == null ? true : can(regex("^[a-z][a-z0-9]*\\.(nano|micro|small|medium|large|xlarge)$", var.tipo_instancia))
    error_message = "tipo_instancia debe tener la forma familia.tamaño (ej. t3.micro, t3.small, t3.medium)."
  }
}

variable "regiones_permitidas" {
  type        = list(string)
  description = "Regiones en las que se permite desplegar. aws_region debe estar en esta lista."
  default     = ["us-east-1", "us-west-2"]
}

variable "reglas_seguridad" {
  type = list(object({
    nombre      = string
    destino     = string                 # alb | servidores | rds
    puerto      = number
    cidr        = optional(string, null) # null = IP pública del estudiante (checkip)
    ambientes   = list(string)
    descripcion = string
  }))
  description = "Política de seguridad por ambiente: qué puertos se abren, hacia qué grupo y en qué ambientes."

  default = [
    {
      nombre      = "http-publico"
      destino     = "alb"
      puerto      = 80
      cidr        = "0.0.0.0/0"
      ambientes   = ["dev", "qa", "staging", "prod"]
      descripcion = "HTTP publico hacia los balanceadores"
    },
    {
      nombre      = "ssh-admin"
      destino     = "servidores"
      puerto      = 22
      ambientes   = ["dev"]
      descripcion = "SSH de administracion desde la IP del estudiante"
    },
    {
      nombre      = "mysql-admin"
      destino     = "rds"
      puerto      = 3306
      ambientes   = ["dev"]
      descripcion = "MySQL desde la IP del estudiante (DBeaver o Workbench)"
    },
  ]

  validation {
    condition     = alltrue([for r in var.reglas_seguridad : contains(["alb", "servidores", "rds"], r.destino)])
    error_message = "Cada regla debe tener destino 'alb', 'servidores' o 'rds'."
  }

  validation {
    condition     = alltrue([for r in var.reglas_seguridad : r.puerto >= 1 && r.puerto <= 65535])
    error_message = "El puerto de cada regla debe estar entre 1 y 65535."
  }

  validation {
    condition     = alltrue([for r in var.reglas_seguridad : alltrue([for a in r.ambientes : contains(["dev", "qa", "staging", "prod"], a)])])
    error_message = "Los ambientes de cada regla deben ser dev, qa, staging o prod."
  }
}

variable "empresa" {
  type        = string
  description = "Nombre de la empresa. Se normaliza a minúsculas y sin espacios para formar el prefijo de nombres."
  default     = "Empresa"

  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9 _-]{1,19}$", trimspace(var.empresa)))
    error_message = "empresa debe empezar con una letra y tener entre 2 y 20 caracteres (letras, números, espacio, guion o guion bajo)."
  }
}

variable "proyecto" {
  type        = string
  description = "Nombre del proyecto. Se normaliza igual que empresa."
  default     = "Proyecto"

  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9 _-]{1,19}$", trimspace(var.proyecto)))
    error_message = "proyecto debe empezar con una letra y tener entre 2 y 20 caracteres (letras, números, espacio, guion o guion bajo)."
  }
}

variable "integrantes" {
  type        = list(string)
  description = "Integrantes del proyecto. Se muestran con title() en la página web y en la etiqueta Owner."
  default     = ["felipe gonzález"]

  validation {
    condition     = length(var.integrantes) >= 1 && alltrue([for n in var.integrantes : length(trimspace(n)) > 0])
    error_message = "integrantes debe contener al menos un nombre no vacío."
  }
}

variable "vpc_cidr" {
  type        = string
  description = "Bloque CIDR de la VPC. De él se derivan todas las subredes con cidrsubnet()."

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr no es un bloque CIDR IPv4 válido (ejemplo: 10.10.0.0/16)."
  }

  validation {
    condition     = can(regex("/(1[6-9]|20)$", var.vpc_cidr))
    error_message = "vpc_cidr debe tener un prefijo entre /16 y /20: las subredes se calculan sumando 8 bits (/24 a /28)."
  }

  validation {
    condition     = try(cidrhost(var.vpc_cidr, 0) == split("/", var.vpc_cidr)[0], false)
    error_message = "vpc_cidr debe ser la dirección de red (ej. 10.10.0.0/16, no 10.10.5.0/16)."
  }
}

variable "cantidad_zonas" {
  type        = number
  description = "Cantidad de zonas de disponibilidad (2 o 3). Se usa con slice() sobre las AZ disponibles."
  default     = 2

  validation {
    condition     = var.cantidad_zonas >= 2 && var.cantidad_zonas <= 3 && floor(var.cantidad_zonas) == var.cantidad_zonas
    error_message = "cantidad_zonas debe ser 2 o 3 (el ALB y RDS exigen al menos 2 zonas)."
  }
}

variable "crear_subred_datos" {
  type        = bool
  description = "Si es true, se crean subredes de datos dedicadas para RDS. qa y prod lo exigen (precondition)."
  default     = true
}

variable "conservar_datos" {
  type        = bool
  description = "Solo afecta a dev: si es true, RDS toma un snapshot final al destruir. qa y prod siempre lo toman."
  default     = false
}

variable "snapshot_restauracion" {
  type        = string
  description = "Identificador de un snapshot de RDS desde el cual recrear la base. null (o vacío) = base nueva."
  default     = null

  validation {
    condition     = var.snapshot_restauracion == null ? true : (trimspace(var.snapshot_restauracion) == "" || can(regex("^[a-zA-Z][a-zA-Z0-9-]{0,254}$", trimspace(var.snapshot_restauracion))))
    error_message = "snapshot_restauracion debe ser un identificador de snapshot de RDS válido (letras, números y guiones; empieza con letra)."
  }
}

variable "aws_region" {
  type        = string
  description = "Región de AWS. El Learner Lab trabaja en us-east-1 (y permite us-west-2)."
  default     = "us-east-1"

  validation {
    condition     = contains(var.regiones_permitidas, var.aws_region)
    error_message = "aws_region debe estar en regiones_permitidas (por defecto us-east-1 o us-west-2)."
  }
}

variable "asignatura" {
  type        = string
  description = "Sigla de la asignatura, usada en la etiqueta Asignatura."
  default     = "auy1103"
}

variable "llave_ssh" {
  type        = string
  description = "Par de llaves EC2 existente para la regla de administración (solo se asocia en dev). En el Learner Lab existe 'vockey'."
  default     = "vockey"
}
