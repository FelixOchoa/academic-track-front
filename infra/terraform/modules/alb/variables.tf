variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "security_group_id" {
  type = string
}

variable "certificate_validity_hours" {
  description = "Vigencia del certificado autofirmado (por defecto 90 días)."
  type        = number
  default     = 2160
}

variable "tags" {
  type    = map(string)
  default = {}
}
