output "internal_ips" {
  value = { for name, vm in aws_instance.node : name => vm.private_ip }
}
