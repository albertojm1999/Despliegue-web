#!/bin/bash
export DEBIAN_FRONTEND=noninteractive
apt update -y
apt install -y nginx
echo "<h1>Servidor de ${nombre}</h1><p>Desplegado con Terraform</p>" > /var/www/html/index.html
systemctl enable --now nginx
