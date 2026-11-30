output "names" {
  value = { for key, secret in aws_secretsmanager_secret.secret : key => secret.name }
}
