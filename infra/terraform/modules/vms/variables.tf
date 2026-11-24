variable "config" {}

variable "vm_clouds" {
  type = map(string)
}

variable "network" {}

variable "firewall" {}

variable "bastion" {}

variable "service_accounts" {}
