variable "name" {
  description = "Nombre del servicio, de la familia de la task definition y del log group."
  type        = string
}

variable "region" {
  type = string
}

variable "cluster_id" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "image" {
  description = "Imagen completa con etiqueta (repositorio:tag)."
  type        = string
}

variable "container_name" {
  type = string
}

variable "container_port" {
  type = number
}

variable "cpu" {
  description = "Unidades de CPU de la tarea (256 = 0,25 vCPU)."
  type        = number
}

variable "memory" {
  description = "Memoria de la tarea en MiB."
  type        = number
}

variable "environment" {
  description = "Variables de entorno no sensibles."
  type        = map(string)
  default     = {}
}

variable "secrets" {
  description = "Variables de entorno sensibles: nombre => ARN del secreto en Secrets Manager."
  type        = map(string)
  default     = {}
}

variable "execution_role_arn" {
  type = string
}

variable "task_role_arn" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "security_group_ids" {
  type = list(string)
}

variable "target_group_arn" {
  type = string
}

variable "target_group_arn_suffix" {
  type = string
}

variable "alb_arn_suffix" {
  type = string
}

variable "min_count" {
  description = "Tareas mínimas (>= número de zonas para tolerar la caída de una)."
  type        = number
  default     = 2
}

variable "max_count" {
  description = "Techo del autoescalado: también es el techo de gasto del servicio."
  type        = number
  default     = 4
}

variable "cpu_target" {
  description = "CPU promedio objetivo (%) de la política de seguimiento."
  type        = number
  default     = 50
}

variable "requests_per_target" {
  description = "Solicitudes por tarea por minuto objetivo (0 desactiva la política)."
  type        = number
  default     = 0
}

variable "scale_out_cooldown" {
  type    = number
  default = 60
}

variable "scale_in_cooldown" {
  type    = number
  default = 120
}

variable "health_check_grace_seconds" {
  type    = number
  default = 60
}

variable "log_retention_days" {
  type    = number
  default = 14
}

variable "tags" {
  type    = map(string)
  default = {}
}
