module "gcp" {
  source = "./gcp"

  config     = var.config
  project_id = var.project_id
}
