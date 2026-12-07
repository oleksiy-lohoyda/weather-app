module "gcp" {
  source = "./gcp"
  count  = length([for name, cloud in var.vm_clouds : name if cloud == "gcp" && lookup(var.config.vms.instances[name], "role", "") == "server"]) > 0 ? 1 : 0

  config  = var.config
  network = var.network.gcp
  servers = {
    for name, cloud in var.vm_clouds : name => var.vms.self_links.gcp[name]
    if cloud == "gcp" && lookup(var.config.vms.instances[name], "role", "") == "server"
  }
}
