locals {
  vm_clouds = {
    for name, vm in local.config.vms.instances : name => try(vm.cloud, local.config.project.cloud)
    if length(try(vm.only_for, {})) == 0 || anytrue([for setting, value in try(vm.only_for, {}) : lookup(local.config.app, setting, null) == value])
  }
}
