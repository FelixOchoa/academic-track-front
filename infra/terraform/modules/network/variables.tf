variable "name" {
  description = "Prefijo de los nombres."
  type        = string
}

variable "region" {
  type = string
}

variable "cidr" {
  description = "Bloque de la VPC."
  type        = string
}

variable "azs" {
  description = "Zonas de disponibilidad (mínimo 2 para alta disponibilidad)."
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 2
    error_message = "La alta disponibilidad exige al menos dos zonas."
  }
}

variable "public_subnet_cidrs" {
  type = list(string)
}

variable "app_subnet_cidrs" {
  type = list(string)
}

variable "data_subnet_cidrs" {
  type = list(string)
}

variable "nat_gateway_per_az" {
  description = "true: un NAT por zona (alta disponibilidad). false: un solo NAT (más barato, punto único de falla)."
  type        = bool
  default     = true
}

variable "tags" {
  type    = map(string)
  default = {}
}
