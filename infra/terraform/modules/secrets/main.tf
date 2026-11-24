module "gcp" {
  source = "./gcp"

  config           = var.config
  service_accounts = var.service_accounts
}
