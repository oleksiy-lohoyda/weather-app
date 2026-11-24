resource "aws_iam_role" "vm" {
  for_each = toset(var.vms)

  name = "${var.config.project.prefix}-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "vm" {
  for_each = {
    for item in flatten([
      for name in var.vms : [
        for arn in try(var.config.service_accounts[name].aws_policies, []) : { vm = name, arn = arn }
      ]
    ]) : "${item.vm}/${item.arn}" => item
  }

  role       = aws_iam_role.vm[each.value.vm].name
  policy_arn = each.value.arn
}

resource "aws_iam_instance_profile" "vm" {
  for_each = aws_iam_role.vm

  name = each.value.name
  role = each.value.name
}
