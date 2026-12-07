resource "aws_security_group" "bastion" {
  name   = "${var.config.project.prefix}-bastion"
  vpc_id = var.vpc_id

  tags = {
    Name = "${var.config.project.prefix}-bastion"
  }
}

resource "aws_security_group" "node" {
  for_each = toset(var.vms)

  name   = "${var.config.project.prefix}-${each.key}"
  vpc_id = var.vpc_id

  tags = {
    Name = "${var.config.project.prefix}-${each.key}"
  }
}

resource "aws_vpc_security_group_egress_rule" "all" {
  for_each = merge({ bastion = aws_security_group.bastion.id }, { for name, group in aws_security_group.node : name => group.id })

  security_group_id = each.value
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "ssh_bastion" {
  for_each = toset(var.config.firewall.admin_ranges)

  security_group_id = aws_security_group.bastion.id
  ip_protocol       = "tcp"
  from_port         = var.config.ssh.port
  to_port           = var.config.ssh.port
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_ingress_rule" "egress_gateway" {
  security_group_id = aws_security_group.bastion.id
  ip_protocol       = "-1"
  cidr_ipv4         = var.nodes_cidr
}

resource "aws_vpc_security_group_ingress_rule" "ssh_nodes" {
  for_each = aws_security_group.node

  security_group_id            = each.value.id
  ip_protocol                  = "tcp"
  from_port                    = var.config.ssh.port
  to_port                      = var.config.ssh.port
  referenced_security_group_id = aws_security_group.bastion.id
}

resource "aws_vpc_security_group_ingress_rule" "rule" {
  for_each = {
    for item in flatten([
      for name, rule in var.config.firewall.rules : [
        for combination in setproduct(rule.from, rule.to, rule.ports) : {
          rule = name, from = combination[0], to = combination[1], port = combination[2]
        }
        if contains(keys(var.vm_ips), combination[0]) && contains(var.vms, combination[1])
      ]
    ]) : "${item.rule}/${item.from}/${item.to}/${item.port}" => item
  }

  security_group_id            = aws_security_group.node[each.value.to].id
  ip_protocol                  = lookup(var.config.firewall.rules[each.value.rule], "protocol", "tcp")
  from_port                    = each.value.port
  to_port                      = each.value.port
  referenced_security_group_id = contains(var.vms, each.value.from) ? aws_security_group.node[each.value.from].id : null
  cidr_ipv4                    = contains(var.vms, each.value.from) ? null : "${var.vm_ips[each.value.from]}/32"
}

resource "aws_vpc_security_group_ingress_rule" "tailscale" {
  security_group_id = aws_security_group.bastion.id
  ip_protocol       = "udp"
  from_port         = var.config.vpn.tailscale.port
  to_port           = var.config.vpn.tailscale.port
  cidr_ipv4         = "0.0.0.0/0"
}
