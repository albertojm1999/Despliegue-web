cidr-block-vpc = ["10.10.0.0/16"]
cidr-block-subnet = ["10.10.1.0/24"]
nombres = [ "PRINCIPAL", "PUBLICA" , "DESARROLLO"]
entornos = {
    desarrollo = {
        instance_type = "t3.micro"
        nombre        = "desarrollo"
    }
    pruebas = {
        instance_type = "t3.micro"
        nombre        = "pruebas"
    }
}
availability_zone = "us-east-1a"