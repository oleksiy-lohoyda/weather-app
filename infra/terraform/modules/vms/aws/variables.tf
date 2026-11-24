variable "config" {}

variable "network" {}

variable "firewall" {}

variable "vms" {
  type = list(string)
}

variable "user_data" {
  type = map(string)
}

variable "instance_profiles" {
  type = map(string)
}
