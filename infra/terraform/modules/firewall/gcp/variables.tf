variable "config" {}

variable "network" {
  type = string
}

variable "vms" {
  type = list(string)
}

variable "vm_ips" {
  type = map(string)
}
