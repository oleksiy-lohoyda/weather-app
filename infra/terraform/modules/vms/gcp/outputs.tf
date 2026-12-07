output "internal_ips" {
  value = { for name, vm in google_compute_instance.node : name => vm.network_interface[0].network_ip }
}

output "self_links" {
  value = { for name, vm in google_compute_instance.node : name => vm.self_link }
}
