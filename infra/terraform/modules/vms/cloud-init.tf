locals {
  user_data = {
    for name, cloud in var.vm_clouds : name => "#cloud-config\n${yamlencode({
      users = [
        for user, key in var.config.ssh.public_keys : {
          name                = user
          shell               = "/bin/bash"
          sudo                = "ALL=(ALL) NOPASSWD:ALL"
          lock_passwd         = true
          ssh_authorized_keys = [key]
        }
      ]

      write_files = [
        {
          path        = "/etc/systemd/system/ssh.socket.d/10-weather-port.conf"
          permissions = "0644"
          content     = templatefile("${path.module}/templates/ssh-socket.conf.tftpl", { port = var.config.ssh.port })
        },
        {
          path        = "/etc/ssh/sshd_config.d/10-weather.conf"
          permissions = "0644"
          content = templatefile("${path.module}/templates/sshd-node.conf.tftpl", {
            allow_users = join(" ", [for user in keys(var.config.ssh.public_keys) : "${user}@${var.bastion.private_ips[cloud]}"])
          })
        },
        {
          path        = "/var/lib/weather-forecast/setup.sh"
          permissions = "0700"
          content     = file("${path.module}/scripts/setup.sh")
        },
      ]

      runcmd = [["/var/lib/weather-forecast/setup.sh"]]
    })}"
  }
}
