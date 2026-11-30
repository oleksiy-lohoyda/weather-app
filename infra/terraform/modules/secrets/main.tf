module "gcp" {
  source = "./gcp"

  config           = var.config
  service_accounts = var.service_accounts
}

module "aws" {
  source = "./aws"
  count  = length(var.aws_roles) > 0 ? 1 : 0

  config = var.config
  roles  = var.aws_roles
}
