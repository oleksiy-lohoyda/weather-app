resource "google_compute_global_address" "peering" {
  name          = "${var.config.project.prefix}-cloudsql-peering"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = try(var.config.cloudsql.peering_address, null)
  prefix_length = try(var.config.cloudsql.peering_prefix_length, 20)
  network       = var.network_id
}

resource "google_service_networking_connection" "peering" {
  network                 = var.network_id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.peering.name]
  deletion_policy         = "ABANDON"
}

resource "google_sql_database_instance" "db" {
  name                = "${var.config.project.prefix}-db"
  database_version    = var.config.cloudsql.version
  deletion_protection = try(var.config.cloudsql.deletion_protection, true)

  settings {
    tier              = try(var.config.cloudsql.tier, "db-f1-micro")
    edition           = try(var.config.cloudsql.edition, "ENTERPRISE")
    availability_type = "ZONAL"
    disk_size         = try(var.config.cloudsql.disk_gb, 10)

    location_preference {
      zone = var.config.location.gcp.zone
    }

    backup_configuration {
      enabled = true
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.network_id
      ssl_mode        = "ENCRYPTED_ONLY"
    }
  }

  depends_on = [google_service_networking_connection.peering]
}

resource "google_sql_database" "app" {
  name     = var.config.app.database_name
  instance = google_sql_database_instance.db.name
}
