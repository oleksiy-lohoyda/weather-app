module "gcp" {
  source = "./gcp"
  count  = contains(values(var.vm_clouds), "gcp") ? 1 : 0

  config           = var.config
  network          = var.network.gcp
  vms              = [for name, cloud in var.vm_clouds : name if cloud == "gcp"]
  user_data        = local.user_data
  service_accounts = var.service_accounts.emails
}

module "aws" {
  source = "./aws"
  count  = contains(values(var.vm_clouds), "aws") ? 1 : 0

  config            = var.config
  network           = var.network.aws
  firewall          = var.firewall.aws
  vms               = [for name, cloud in var.vm_clouds : name if cloud == "aws"]
  user_data         = local.user_data
  instance_profiles = var.service_accounts.aws_instance_profiles
}
