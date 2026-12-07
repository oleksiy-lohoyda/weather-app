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
    if length(setintersection(rule.from, keys(var.vm_ips))) > 0 && length(setintersection(rule.to, var.vms)) > 0
  }

  name          = "${var.config.project.prefix}-int-${each.key}"
  network       = var.network
  source_tags   = length(setintersection(each.value.from, var.vms)) > 0 ? tolist(setintersection(each.value.from, var.vms)) : null
  source_ranges = length(setsubtract(setintersection(each.value.from, keys(var.vm_ips)), var.vms)) > 0 ? [for name in setsubtract(setintersection(each.value.from, keys(var.vm_ips)), var.vms) : "${var.vm_ips[name]}/32"] : null
  target_tags   = tolist(setintersection(each.value.to, var.vms))

  allow {
    protocol = lookup(each.value, "protocol", "tcp")
    ports    = each.value.ports
  }
}

resource "google_compute_firewall" "tailscale" {
  name          = "${var.config.project.prefix}-ext-tailscale"
  network       = var.network
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["bastion"]

  allow {
    protocol = "udp"
    ports    = [var.config.vpn.tailscale.port]
  }
}
