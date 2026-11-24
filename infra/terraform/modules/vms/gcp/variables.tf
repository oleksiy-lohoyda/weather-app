variable "config" {}

variable "network" {}

variable "vms" {
  type = list(string)
}

variable "user_data" {
  type = map(string)
}

variable "service_accounts" {
  type = map(string)
}
