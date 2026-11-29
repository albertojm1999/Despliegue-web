resource "aws_vpc" "my-vpc" {
    cidr_block = var.cidr-block-vpc[0]
    tags = {
        Name = "VPC - ${var.nombres[0]}"
    }
}

resource "aws_subnet" "subred-principal" {
    vpc_id = aws_vpc.my-vpc.id
    cidr_block = var.cidr-block-subnet[0]
    availability_zone = var.availability_zone
    map_public_ip_on_launch = true
    tags = {
        Name = "SUBRED - ${var.nombres[1]}"
    }
}

resource "aws_internet_gateway" "igw-principal" {
    vpc_id = aws_vpc.my-vpc.id
    tags = {
        Name = "IGW - ${var.nombres[0]}"
    }
}

resource "aws_route_table" "route-table" {
    vpc_id = aws_vpc.my-vpc.id
    route {
        cidr_block = "0.0.0.0/0"
        gateway_id = aws_internet_gateway.igw-principal.id
    }
}

resource "aws_route_table_association" "table-association" {
    subnet_id = aws_subnet.subred-principal.id
    route_table_id = aws_route_table.route-table.id
}

resource "aws_security_group" "sg-web" {
    name   = "mysg-web"
    vpc_id = aws_vpc.my-vpc.id

    ingress {
        from_port   = 80
        to_port     = 80
        protocol    = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
    }

    egress {
        from_port   = 0
        to_port     = 0
        protocol    = "-1"
        cidr_blocks = ["0.0.0.0/0"]
    }
}


