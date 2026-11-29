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



variable "entornos" {
    description = "Valores para los entornos"
    type = map(object({
        instance_type = string
        nombre = string
    }))
}

variable "crear_pruebas" {
    description = "para crear pruebas"
    type = bool
    default = true
}

variable "availability_zone" {
    type = string
}