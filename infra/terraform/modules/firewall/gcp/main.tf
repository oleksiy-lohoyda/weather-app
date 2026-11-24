resource "google_compute_firewall" "ssh_bastion" {
  name          = "${var.config.project.prefix}-ext-ssh-bastion"
  network       = var.network
  source_ranges = var.config.firewall.admin_ranges
  target_tags   = ["bastion"]

  allow {
    protocol = "tcp"
    ports    = [var.config.ssh.port]
  }
}

resource "google_compute_firewall" "ssh_nodes" {
  name        = "${var.config.project.prefix}-int-ssh-nodes"
  network     = var.network
  source_tags = ["bastion"]
  target_tags = ["via-bastion"]

  allow {
    protocol = "tcp"
    ports    = [var.config.ssh.port]
  }
}

resource "google_compute_firewall" "egress_gateway" {
  name        = "${var.config.project.prefix}-int-egress-gateway"
  network     = var.network
  source_tags = ["via-bastion"]
  target_tags = ["bastion"]

  allow {
    protocol = "all"
  }
}

resource "google_compute_firewall" "rule" {
  for_each = {
    for name, rule in var.config.firewall.rules : name => rule
    if length(setintersection(rule.from, var.vms)) > 0 && length(setintersection(rule.to, var.vms)) > 0
  }

  name        = "${var.config.project.prefix}-int-${each.key}"
  network     = var.network
  source_tags = tolist(setintersection(each.value.from, var.vms))
  target_tags = tolist(setintersection(each.value.to, var.vms))

  allow {
    protocol = "tcp"
    ports    = each.value.ports
  }
}
