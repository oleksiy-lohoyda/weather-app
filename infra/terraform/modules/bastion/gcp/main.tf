resource "google_compute_address" "bastion" {
  name = "${var.config.project.prefix}-bastion-ip"
}

resource "terraform_data" "user_data" {
  input = var.user_data
}

resource "google_compute_instance" "bastion" {
  name                      = "${var.config.project.prefix}-bastion"
  machine_type              = var.config.vms.sizes[var.config.vms.defaults.size].gcp
  tags                      = ["bastion"]
  can_ip_forward            = true
  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = var.config.vms.images[var.config.vms.defaults.image].gcp
      size  = var.config.vms.defaults.boot_disk_gb
      type  = var.config.vms.disk_types[var.config.vms.defaults.disk_type].gcp
    }
  }

  network_interface {
    subnetwork = var.network.subnet_id
    network_ip = var.ip

    access_config {
      nat_ip = google_compute_address.bastion.address
    }
  }

  service_account {
    email  = var.service_account
    scopes = ["cloud-platform"]
  }

  metadata = {
    user-data              = var.user_data
    block-project-ssh-keys = "true"
  }

  lifecycle {
    replace_triggered_by = [terraform_data.user_data]
  }
}

resource "google_compute_route" "egress" {
  name              = "${var.config.project.prefix}-vpc-egress"
  network           = var.network.network_name
  dest_range        = "0.0.0.0/0"
  priority          = 800
  tags              = ["via-bastion"]
  next_hop_instance = google_compute_instance.bastion.self_link
}

resource "google_compute_route" "remote" {
  for_each = toset(var.remote_cidrs)

  name              = "${var.config.project.prefix}-vpn-${replace(replace(each.key, ".", "-"), "/", "-")}"
  network           = var.network.network_name
  dest_range        = each.key
  priority          = 700
  tags              = ["via-bastion"]
  next_hop_instance = google_compute_instance.bastion.self_link
}
