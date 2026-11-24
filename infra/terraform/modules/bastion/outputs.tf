output "private_ips" {
  value = {
    gcp = try(module.gcp[0].private_ip, null)
    aws = try(module.aws[0].private_ip, null)
  }
}

output "public_ips" {
  value = {
    gcp = try(module.gcp[0].public_ip, null)
    aws = try(module.aws[0].public_ip, null)
  }
}
