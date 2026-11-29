resource "aws_instance" "servidor" {
    ami                         = var.ami
    instance_type               = var.instance_type
    subnet_id                   = var.subnet_id
    vpc_security_group_ids      = [ var.security_group_id ]

    user_data = templatefile("${path.module}/user_data.sh", {
        nombre = var.nombre
    })
    user_data_replace_on_change = true

    tags = {
        Name = "EC2 - ${var.nombre}"
    }
}

resource "aws_eip" "ip-elastica-instancia" {
    instance = aws_instance.servidor.id
}

