output "names" {
  value = {
    gcp = module.gcp.names
    aws = try(module.aws[0].names, {})
  }
}
