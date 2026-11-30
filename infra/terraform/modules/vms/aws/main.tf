locals {
  defaults = var.config.vms.defaults
  vms      = { for name in var.vms : name => merge(local.defaults, var.config.vms.instances[name]) }
}

data "aws_ami" "image" {
  for_each = var.config.vms.images

  owners      = [each.value.aws.owner]
  most_recent = true

  filter {
    name   = "name"
    values = [each.value.aws.name]
  }
}

resource "aws_instance" "node" {
  for_each = local.vms

  ami                    = data.aws_ami.image[each.value.image].id
  instance_type          = var.config.vms.sizes[each.value.size].aws
  subnet_id              = var.network.nodes_subnet_id
  private_ip             = cidrhost(var.network.nodes_cidr, each.value.host_number)
  vpc_security_group_ids = [var.firewall.node_security_groups[each.key]]
  iam_instance_profile   = var.instance_profiles[each.key]
  user_data              = var.user_data[each.key]

  root_block_device {
    volume_size = each.value.boot_disk_gb
    volume_type = var.config.vms.disk_types[each.value.disk_type].aws
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name = "${var.config.project.prefix}-${each.key}"
  }

  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_ebs_volume" "data" {
  for_each = {
    for item in flatten([
      for name, vm in local.vms : [for index, disk in vm.disks : merge(disk, { vm = name, index = index })]
    ]) : "${item.vm}-disk-${item.index + 1}" => item
  }

  availability_zone = var.config.location.aws.zone
  size              = each.value.size_gb
  type              = var.config.vms.disk_types[try(each.value.type, local.vms[each.value.vm].disk_type)].aws

  tags = {
    Name = "${var.config.project.prefix}-${each.key}"
  }
}

resource "aws_volume_attachment" "data" {
  for_each = {
    for item in flatten([
      for name, vm in local.vms : [for index, disk in vm.disks : merge(disk, { vm = name, index = index })]
    ]) : "${item.vm}-disk-${item.index + 1}" => item
  }

  device_name = "/dev/sd${["f", "g", "h", "i", "j"][each.value.index]}"
  volume_id   = aws_ebs_volume.data[each.key].id
  instance_id = aws_instance.node[each.value.vm].id
}
