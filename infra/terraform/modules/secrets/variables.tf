variable "config" {}

variable "service_accounts" {
  type = map(string)
}

variable "aws_roles" {
  type = map(string)
}
