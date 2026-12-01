# ---------------------------------------------------------------- General
variable "region" {
  description = "Región de AWS (el Learner Lab permite us-east-1 y us-west-2)."
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Prefijo de todos los recursos."
  type        = string
  default     = "acadtrack"
}

variable "lab_role_name" {
  description = "Rol IAM existente para ECS y Lambda. El Learner Lab no permite crear roles."
  type        = string
  default     = "LabRole"
}

# ---------------------------------------------------------------- Etiquetas (Anexo F)
variable "project_tag" {
  type    = string
  default = "Academic-Track"
}

variable "environment" {
  type    = string
  default = "academico-lab"
}

variable "owner" {
  type    = string
  default = "Equipo-Academic-Track"
}

variable "expiration_date" {
  description = "Fecha (AAAA-MM-DD) en que los recursos deben revisarse y retirarse."
  type        = string
  default     = "2026-12-15"
}

# ---------------------------------------------------------------- Red
variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "azs" {
  type    = list(string)
  default = ["us-east-1a", "us-east-1b"]
}

variable "public_subnet_cidrs" {
  type    = list(string)
  default = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "app_subnet_cidrs" {
  type    = list(string)
  default = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "data_subnet_cidrs" {
  type    = list(string)
  default = ["10.0.31.0/24", "10.0.32.0/24"]
}

variable "nat_gateway_per_az" {
  description = "Un NAT por zona (alta disponibilidad) o uno solo (ahorro de ~USD 36/mes)."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------- Aplicación
variable "image_tag" {
  description = "Etiqueta inmutable de las imágenes en ECR; cambiarla provoca un rolling update."
  type        = string
  default     = "1.0"
}

variable "lambda_zip_path" {
  type    = string
  default = "build/indicator-processor.zip"
}

variable "frontend" {
  description = "Tamaño y escalado del servicio frontend."
  type = object({
    cpu                 = number
    memory              = number
    min_count           = number
    max_count           = number
    cpu_target          = number
    requests_per_target = number
  })
  default = {
    cpu                 = 256
    memory              = 512
    min_count           = 2
    max_count           = 4
    cpu_target          = 50
    requests_per_target = 1000
  }
}

variable "backend" {
  description = "Tamaño y escalado del servicio backend."
  type = object({
    cpu                 = number
    memory              = number
    min_count           = number
    max_count           = number
    cpu_target          = number
    requests_per_target = number
  })
  default = {
    cpu                 = 512
    memory              = 1024
    min_count           = 2
    max_count           = 4
    cpu_target          = 50
    requests_per_target = 1000
  }
}

# ---------------------------------------------------------------- Datos
variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "db_multi_az" {
  type    = bool
  default = true
}

variable "db_backup_retention_days" {
  type    = number
  default = 7
}

# ---------------------------------------------------------------- Operación y costos
variable "alarm_email" {
  description = "Correo para alarmas y avisos de presupuesto (hay que confirmar la suscripción)."
  type        = string
  default     = ""
}

variable "enable_budget" {
  description = "Crea un presupuesto en AWS Budgets (desactivar si el laboratorio no lo permite)."
  type        = bool
  default     = true
}

variable "monthly_budget_usd" {
  type    = number
  default = 100
}

variable "log_retention_days" {
  type    = number
  default = 14
}
