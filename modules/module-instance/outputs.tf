output "id" {
    value       = aws_instance.servidor.id
    description = "ID de la instancia"
}

output "public_ip" {
    value       = aws_eip.ip-elastica-instancia.public_ip
    description = "IP pública de la instancia"
}
