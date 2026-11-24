module "gcp" {
  source = "./gcp"

  config      = var.config
  alert_email = var.alert_email
}
