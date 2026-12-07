resource "google_compute_instance_group" "k3s_servers" {
  name      = "${var.config.project.prefix}-k3s-servers"
  zone      = var.config.location.gcp.zone
  instances = values(var.servers)
}

resource "google_compute_region_health_check" "k3s_api" {
  name   = "${var.config.project.prefix}-k3s-api"
  region = var.config.location.gcp.region

  tcp_health_check {
    port = var.config.k3s.api_port
  }
}

resource "google_compute_region_backend_service" "k3s_api" {
  name                  = "${var.config.project.prefix}-k3s-api"
  region                = var.config.location.gcp.region
  protocol              = "TCP"
  load_balancing_scheme = "INTERNAL"
  health_checks         = [google_compute_region_health_check.k3s_api.id]

  backend {
    group          = google_compute_instance_group.k3s_servers.id
    balancing_mode = "CONNECTION"
  }
}

resource "google_compute_forwarding_rule" "k3s_api" {
  name                  = "${var.config.project.prefix}-k3s-api"
  region                = var.config.location.gcp.region
  load_balancing_scheme = "INTERNAL"
  backend_service       = google_compute_region_backend_service.k3s_api.id
  ip_protocol           = "TCP"
  ports                 = [var.config.k3s.api_port]
  network               = var.network.network_id
  subnetwork            = var.network.subnet_id
  ip_address            = cidrhost(var.network.nodes_cidr, var.config.k3s.load_balancer.host_number)
}

resource "google_compute_firewall" "k3s_health_check" {
  name          = "${var.config.project.prefix}-int-k3s-health-check"
  network       = var.network.network_name
  source_ranges = var.config.k3s.load_balancer.health_check_ranges
  target_tags   = keys(var.servers)

  allow {
    protocol = "tcp"
    ports    = [var.config.k3s.api_port]
  }
}
