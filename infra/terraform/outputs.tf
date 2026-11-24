output "vm_clouds" {
  value = local.vm_clouds
}

output "bastion_ips" {
  value = module.bastion.public_ips
}

output "internal_ips" {
  value = module.vms.internal_ips
}

output "secrets" {
  value = module.secrets.names
}

output "cloudsql" {
  value = module.database.cloudsql
}
