variable "config" {}

variable "network" {}

variable "ip" {
  type = string
}

variable "user_data" {
  type = string
}

variable "service_account" {
  type = string
}

variable "remote_cidrs" {
  type = list(string)
}
