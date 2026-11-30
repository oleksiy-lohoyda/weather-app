locals {
  vm_ips = {
    for name, cloud in var.vm_clouds : name => cidrhost(var.network[cloud].nodes_cidr, var.config.vms.instances[name].host_number)
  }
}

module "gcp" {
  source = "./gcp"
  count  = contains(values(var.vm_clouds), "gcp") ? 1 : 0

  config  = var.config
  network = var.network.gcp.network_name
  vms     = [for name, cloud in var.vm_clouds : name if cloud == "gcp"]
  vm_ips  = local.vm_ips
}

module "aws" {
  source = "./aws"
  count  = contains(values(var.vm_clouds), "aws") ? 1 : 0

  config     = var.config
  vpc_id     = var.network.aws.vpc_id
  nodes_cidr = var.network.aws.nodes_cidr
  vms        = [for name, cloud in var.vm_clouds : name if cloud == "aws"]
  vm_ips     = local.vm_ips
}
