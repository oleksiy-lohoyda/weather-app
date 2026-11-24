output "vpc_id" {
  value = aws_vpc.vpc.id
}

output "bastion_subnet_id" {
  value = aws_subnet.bastion.id
}

output "nodes_subnet_id" {
  value = aws_subnet.nodes.id
}

output "nodes_route_table_id" {
  value = aws_route_table.nodes.id
}

output "nodes_cidr" {
  value = aws_subnet.nodes.cidr_block
}

output "bastion_cidr" {
  value = aws_subnet.bastion.cidr_block
}
