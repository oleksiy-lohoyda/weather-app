resource "google_artifact_registry_repository" "images" {
  repository_id = var.config.registry.repository
  location      = var.config.location.gcp.region
  format        = "DOCKER"
}

resource "google_artifact_registry_repository_iam_member" "public_read" {
  count = var.config.registry.public_read ? 1 : 0

  location   = google_artifact_registry_repository.images.location
  repository = google_artifact_registry_repository.images.name
  role       = "roles/artifactregistry.reader"
  member     = "allUsers"
}
