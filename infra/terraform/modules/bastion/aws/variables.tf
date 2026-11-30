variable "config" {}

variable "network" {}

variable "ip" {
  type = string
}

variable "security_group" {
  type = string
}

variable "user_data" {
  type = string
}

variable "remote_cidrs" {
  type = list(string)
}

variable "instance_profile" {
  type = string
}
