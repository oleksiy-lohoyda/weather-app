module "gcp" {
  source = "./gcp"

  config     = var.config
  project_id = var.project_id
}

module "aws" {
  source = "./aws"
  count  = contains(values(var.vm_clouds), "aws") ? 1 : 0

  config = var.config
  vms    = concat([for name, cloud in var.vm_clouds : name if cloud == "aws"], ["bastion"])
}
