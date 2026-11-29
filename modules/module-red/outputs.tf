output "vpc-id" {
    value = aws_vpc.my-vpc.id
    description = "Mostramos el ID de la vpc."
}

output "subnet-id" {
    value = aws_subnet.subred-principal.id
    description = "Mostramos el ID de la subnet."
}

output "sg-id" {
    value = aws_security_group.sg-web.id
}