variable "name" {
  type = string
}

variable "account_id" {
  type = string
}

variable "role_arn" {
  description = "Rol de ejecución de la Lambda (LabRole en el Learner Lab)."
  type        = string
}

variable "zip_path" {
  description = "ZIP generado con dotnet publish de AcademicTrack.Lambda.IndicatorProcessor."
  type        = string
}

variable "memory_size" {
  type    = number
  default = 512
}

variable "timeout" {
  type    = number
  default = 60
}

variable "uploads_expiration_days" {
  type    = number
  default = 30
}

variable "log_retention_days" {
  type    = number
  default = 14
}

variable "tags" {
  type    = map(string)
  default = {}
}
