data "aws_ami" "image" {
  owners      = [var.config.vms.images[var.config.vms.defaults.image].aws.owner]
  most_recent = true

  filter {
    name   = "name"
    values = [var.config.vms.images[var.config.vms.defaults.image].aws.name]
  }
}

resource "aws_instance" "bastion" {
  ami                         = data.aws_ami.image.id
  instance_type               = var.config.vms.sizes[var.config.vms.defaults.size].aws
  subnet_id                   = var.network.bastion_subnet_id
  private_ip                  = var.ip
  vpc_security_group_ids      = [var.security_group]
  source_dest_check           = false
  iam_instance_profile        = var.instance_profile
  user_data                   = var.user_data
  user_data_replace_on_change = true

  root_block_device {
    volume_size = var.config.vms.defaults.boot_disk_gb
    volume_type = var.config.vms.disk_types[var.config.vms.defaults.disk_type].aws
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name = "${var.config.project.prefix}-bastion"
  }

  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_eip" "bastion" {
  instance = aws_instance.bastion.id
  domain   = "vpc"

  tags = {
    Name = "${var.config.project.prefix}-bastion-ip"
  }
}

resource "aws_route" "egress" {
  route_table_id         = var.network.nodes_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = aws_instance.bastion.primary_network_interface_id
}

resource "aws_route" "remote" {
  for_each = toset(var.remote_cidrs)

  route_table_id         = var.network.nodes_route_table_id
  destination_cidr_block = each.key
  network_interface_id   = aws_instance.bastion.primary_network_interface_id
}
