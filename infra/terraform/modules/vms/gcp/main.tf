locals {
  defaults = var.config.vms.defaults
  vms      = { for name in var.vms : name => merge(local.defaults, var.config.vms.instances[name]) }
}

resource "google_compute_disk" "data" {
  for_each = {
    for item in flatten([
      for name, vm in local.vms : [for index, disk in vm.disks : merge(disk, { vm = name, index = index })]
    ]) : "${item.vm}-disk-${item.index + 1}" => item
  }

  name = "${var.config.project.prefix}-${each.key}"
  type = var.config.vms.disk_types[try(each.value.type, local.vms[each.value.vm].disk_type)].gcp
  size = each.value.size_gb
}

resource "google_compute_instance" "node" {
  for_each = local.vms

  name                      = "${var.config.project.prefix}-${each.key}"
  machine_type              = var.config.vms.sizes[each.value.size].gcp
  tags                      = [each.key, "via-bastion"]
  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = var.config.vms.images[each.value.image].gcp
      size  = each.value.boot_disk_gb
      type  = var.config.vms.disk_types[each.value.disk_type].gcp
    }
  }

  dynamic "attached_disk" {
    for_each = each.value.disks

    content {
      source      = google_compute_disk.data["${each.key}-disk-${attached_disk.key + 1}"].id
      device_name = "disk-${attached_disk.key + 1}"
    }
  }

  network_interface {
    subnetwork = var.network.subnet_id
    network_ip = cidrhost(var.network.nodes_cidr, each.value.host_number)
  }

  service_account {
    email  = var.service_accounts[each.key]
    scopes = ["cloud-platform"]
  }

  metadata = {
    user-data              = var.user_data[each.key]
    block-project-ssh-keys = "true"
  }
}
