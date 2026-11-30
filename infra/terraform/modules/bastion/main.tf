module "gcp" {
  source = "./gcp"
  count  = contains(values(var.vm_clouds), "gcp") ? 1 : 0

  config          = var.config
  network         = var.network.gcp
  ip              = cidrhost(var.network.gcp.bastion_cidr, 10)
  user_data       = local.user_data.gcp
  service_account = var.service_accounts.emails["bastion"]
  remote_cidrs    = contains(values(var.vm_clouds), "aws") ? [var.config.network.aws.cidr] : []
}

module "aws" {
  source = "./aws"
  count  = contains(values(var.vm_clouds), "aws") ? 1 : 0

  config           = var.config
  network          = var.network.aws
  ip               = cidrhost(var.network.aws.bastion_cidr, 10)
  security_group   = var.firewall.aws.bastion_security_group
  user_data        = local.user_data.aws
  instance_profile = var.service_accounts.aws_instance_profiles["bastion"]
  remote_cidrs     = contains(values(var.vm_clouds), "gcp") ? [var.config.network.gcp.cidr] : []
}
