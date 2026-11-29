variable "cidr-block-vpc" {
    description = "Bloque de red de las vpc"
    type = list(string)
}

variable "cidr-block-subnet" {
    description = "Bloque de red de las subredes"
    type = list(string)
}

variable "nombres" {
    description = "Nombres parametrizados"
    type = list(string)
}

variable "availability_zone" {
    description = "Zona de disponibilidad de la subred"
    type        = string
}