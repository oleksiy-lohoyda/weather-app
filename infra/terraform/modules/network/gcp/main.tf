resource "google_compute_network" "vpc" {
  name                    = "${var.config.project.prefix}-vpc"
  auto_create_subnetworks = false
  mtu                     = var.config.network.gcp.mtu
}

resource "google_compute_subnetwork" "subnet" {
  name          = "${var.config.project.prefix}-subnet"
  network       = google_compute_network.vpc.id
  ip_cidr_range = var.config.network.gcp.cidr
}
