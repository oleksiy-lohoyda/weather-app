module "gcp" {
  source = "./gcp"
  count  = var.config.app.database == "cloudsql" ? 1 : 0

  config     = var.config
  network_id = var.network.gcp.network_id
}
