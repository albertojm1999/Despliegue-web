terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "red" {
    source = "./modules/module-red"
    cidr-block-vpc = var.cidr-block-vpc
    cidr-block-subnet = var.cidr-block-subnet
    nombres = var.nombres
    availability_zone = var.availability_zone
}

locals {
  entornos_activos = {
    for k, v in var.entornos : k => v
    if k != "pruebas" || var.crear_pruebas
  }
}

module "servidor" {
  source   = "./modules/module-instance"
  for_each = local.entornos_activos

  ami               = data.aws_ami.ubuntu_2204.id
  instance_type     = each.value.instance_type
  nombre            = each.value.nombre
  subnet_id         = module.red.subnet-id
  security_group_id = module.red.sg-id
}

output "ips_publicas" {
  description = "IP pública de cada entorno creado"
  value       = { for k, m in module.servidor : k => m.public_ip }
}
