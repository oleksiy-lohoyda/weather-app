output "network_id" {
  value = google_compute_network.vpc.id
}

output "network_name" {
  value = google_compute_network.vpc.name
}

output "subnet_id" {
  value = google_compute_subnetwork.subnet.id
}

output "nodes_cidr" {
  value = google_compute_subnetwork.subnet.ip_cidr_range
}

output "bastion_cidr" {
  value = google_compute_subnetwork.subnet.ip_cidr_range
}
