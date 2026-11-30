variable "config" {}

variable "vpc_id" {
  type = string
}

variable "nodes_cidr" {
  type = string
}

variable "vms" {
  type = list(string)
}

variable "vm_ips" {
  type = map(string)
}
