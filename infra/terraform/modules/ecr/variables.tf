variable "name" {
  type = string
}

variable "repositories" {
  description = "Nombres lógicos de los repositorios (se crean como <name>-<repo>)."
  type        = list(string)
}

variable "keep_images" {
  type    = number
  default = 10
}

variable "force_delete" {
  description = "Permite destruir el repositorio con imágenes (laboratorio)."
  type        = bool
  default     = true
}

variable "tags" {
  type    = map(string)
  default = {}
}
