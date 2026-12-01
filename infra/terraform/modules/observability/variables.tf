variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "alarm_email" {
  description = "Correo que recibe las alarmas y avisos de presupuesto (vacío = sin suscripción)."
  type        = string
  default     = ""
}

variable "alb_arn_suffix" {
  type = string
}

variable "frontend_tg_arn_suffix" {
  type = string
}

variable "backend_tg_arn_suffix" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "frontend_service_name" {
  type = string
}

variable "backend_service_name" {
  type = string
}

variable "db_identifier" {
  type = string
}

variable "lambda_function_name" {
  type = string
}

variable "cpu_target" {
  description = "Se dibuja como línea de referencia en el tablero."
  type        = number
  default     = 50
}

variable "enable_budget" {
  type    = bool
  default = true
}

variable "monthly_budget_usd" {
  type    = number
  default = 100
}

variable "tags" {
  type    = map(string)
  default = {}
}
