output "instance_profiles" {
  value = { for name, profile in aws_iam_instance_profile.vm : name => profile.name }
}

output "roles" {
  value = { for name, role in aws_iam_role.vm : name => role.name }
}
