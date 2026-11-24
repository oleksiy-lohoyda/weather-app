module "gcp" {
  source = "./gcp"
  count  = contains(values(var.vm_clouds), "gcp") || var.config.app.database == "cloudsql" ? 1 : 0

  config = var.config
}

module "aws" {
  source = "./aws"
  count  = contains(values(var.vm_clouds), "aws") ? 1 : 0

  config = var.config
}
