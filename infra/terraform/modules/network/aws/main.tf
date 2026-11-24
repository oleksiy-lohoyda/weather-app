resource "aws_vpc" "vpc" {
  cidr_block           = var.config.network.aws.cidr
  enable_dns_hostnames = true

  tags = {
    Name = "${var.config.project.prefix}-vpc"
  }
}

resource "aws_internet_gateway" "gateway" {
  vpc_id = aws_vpc.vpc.id

  tags = {
    Name = "${var.config.project.prefix}-gateway"
  }
}

resource "aws_subnet" "bastion" {
  vpc_id            = aws_vpc.vpc.id
  cidr_block        = cidrsubnet(var.config.network.aws.cidr, 4, 15)
  availability_zone = var.config.location.aws.zone

  tags = {
    Name = "${var.config.project.prefix}-bastion"
  }
}

resource "aws_subnet" "nodes" {
  vpc_id            = aws_vpc.vpc.id
  cidr_block        = cidrsubnet(var.config.network.aws.cidr, 1, 0)
  availability_zone = var.config.location.aws.zone

  tags = {
    Name = "${var.config.project.prefix}-nodes"
  }
}

resource "aws_route_table" "bastion" {
  vpc_id = aws_vpc.vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.gateway.id
  }

  tags = {
    Name = "${var.config.project.prefix}-bastion"
  }
}

resource "aws_route_table" "nodes" {
  vpc_id = aws_vpc.vpc.id

  tags = {
    Name = "${var.config.project.prefix}-nodes"
  }
}

resource "aws_route_table_association" "bastion" {
  subnet_id      = aws_subnet.bastion.id
  route_table_id = aws_route_table.bastion.id
}

resource "aws_route_table_association" "nodes" {
  subnet_id      = aws_subnet.nodes.id
  route_table_id = aws_route_table.nodes.id
}
