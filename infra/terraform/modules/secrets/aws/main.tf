resource "aws_secretsmanager_secret" "secret" {
  for_each = { for name, secret in var.config.secrets : name => secret if lookup(secret, "aws_copy", false) }

  name                    = "${var.config.project.prefix}-${each.key}"
  recovery_window_in_days = 0
}

resource "aws_iam_role_policy" "accessor" {
  for_each = {
    for account, role in var.roles : account => [
      for name, secret in aws_secretsmanager_secret.secret : secret.arn
      if contains(lookup(var.config.secrets[name], "accessors", []), account)
    ]
    if anytrue([for name, secret in var.config.secrets : lookup(secret, "aws_copy", false) && contains(lookup(secret, "accessors", []), account)])
  }

  name = "${var.config.project.prefix}-secrets"
  role = var.roles[each.key]
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = each.value
    }]
  })
}
