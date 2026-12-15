variable "nombre" {
  type        = string
  description = "Nombre de la instancia (etiqueta Name)"
}

variable "ambiente" {
  type        = string
  description = "Ambiente (dev, qa, prod); se usa en la precondition de tamaño"
}

variable "ami" {
  type        = string
  description = "ID de la AMI"
}

variable "instance_type" {
  type        = string
  description = "Tipo de instancia"
  default     = "t3.micro"
}

variable "subnet_id" {
  type        = string
  description = "Subred donde se crea la instancia"
}

variable "security_group_ids" {
  type        = list(string)
  description = "IDs de los security groups"
}

variable "asociar_ip_publica" {
  type        = bool
  description = "true = la instancia recibe IP pública (dev y qa); false = solo IP privada (prod)"
  default     = true
}

variable "key_name" {
  type        = string
  description = "Par de llaves EC2 existente. null = sin llave"
  default     = null
}

variable "user_data" {
  type        = string
  description = "Script de arranque ya renderizado (templatefile en el módulo raíz)"
  default     = null
}

variable "iam_instance_profile" {
  type        = string
  description = "Perfil IAM existente. null = sin perfil (el Learner Lab no permite crear roles)"
  default     = null
}

variable "tags" {
  type        = map(string)
  description = "Etiquetas propias del servidor; se combinan con Name mediante merge()"
  default     = {}
}
