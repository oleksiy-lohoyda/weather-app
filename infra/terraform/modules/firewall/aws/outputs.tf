output "bastion_security_group" {
  value = aws_security_group.bastion.id
}

output "node_security_groups" {
  value = { for name, group in aws_security_group.node : name => group.id }
}
