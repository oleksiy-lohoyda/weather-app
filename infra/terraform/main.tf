module "network" {
  source = "./modules/network"

  config    = local.config
  vm_clouds = local.vm_clouds
}

module "firewall" {
  source = "./modules/firewall"

  config    = local.config
  vm_clouds = local.vm_clouds
  network   = module.network
}

module "service_accounts" {
  source = "./modules/service_accounts"

  config     = local.config
  project_id = var.project_id
  vm_clouds  = local.vm_clouds
}

module "secrets" {
  source = "./modules/secrets"

  config           = local.config
  service_accounts = module.service_accounts.emails
  aws_roles        = module.service_accounts.aws_roles
}

module "bastion" {
  source = "./modules/bastion"

  config           = local.config
  vm_clouds        = local.vm_clouds
  network          = module.network
  firewall         = module.firewall
  service_accounts = module.service_accounts
}

module "vms" {
  source = "./modules/vms"

  config           = local.config
  vm_clouds        = local.vm_clouds
  network          = module.network
  firewall         = module.firewall
  bastion          = module.bastion
  service_accounts = module.service_accounts
}

module "dns" {
  source = "./modules/dns"

  config = local.config
}

module "monitoring" {
  source = "./modules/monitoring"

  config      = local.config
  alert_email = var.alert_email
}

module "database" {
  source = "./modules/database"

  config  = local.config
  network = module.network
}

module "load_balancer" {
  source = "./modules/load_balancer"

  config    = local.config
  vm_clouds = local.vm_clouds
  network   = module.network
  vms       = module.vms
}

module "registry" {
  source = "./modules/registry"

  config     = local.config
  project_id = var.project_id
}
