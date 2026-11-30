output "emails" {
  value = module.gcp.emails
}

output "aws_instance_profiles" {
  value = try(module.aws[0].instance_profiles, {})
}

output "aws_roles" {
  value = try(module.aws[0].roles, {})
}
