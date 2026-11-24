locals {
  user_data = {
    for cloud in ["gcp", "aws"] : cloud => "#cloud-config\n${yamlencode({
      users = [{
        name                = var.config.ssh.jump_user
        shell               = "/usr/sbin/nologin"
        sudo                = null
        lock_passwd         = true
        ssh_authorized_keys = values(var.config.ssh.public_keys)
      }]

      write_files = [
        {
          path        = "/etc/systemd/system/ssh.socket.d/10-weather-port.conf"
          permissions = "0644"
          content     = templatefile("${path.module}/templates/ssh-socket.conf.tftpl", { port = var.config.ssh.port })
        },
        {
          path        = "/etc/ssh/sshd_config.d/10-weather.conf"
          permissions = "0644"
          content = templatefile("${path.module}/templates/sshd-bastion.conf.tftpl", {
            jump_user = var.config.ssh.jump_user
            port      = var.config.ssh.port
          })
        },
        {
          path        = "/etc/nftables.conf"
          permissions = "0644"
          content     = templatefile("${path.module}/templates/gateway.nft.tftpl", { cidrs = var.config.network[cloud].cidr })
        },
        {
          path        = "/etc/sysctl.d/90-weather-gateway.conf"
          permissions = "0644"
          content     = "net.ipv4.ip_forward = 1\n"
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
