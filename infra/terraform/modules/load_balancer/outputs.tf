output "k3s_api_address" {
  value = {
    gcp = try(module.gcp[0].address, null)
  }
}
