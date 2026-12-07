output "internal_ips" {
  value = {
    gcp = try(module.gcp[0].internal_ips, {})
    aws = try(module.aws[0].internal_ips, {})
  }
}

output "self_links" {
  value = {
    gcp = try(module.gcp[0].self_links, {})
  }
}
