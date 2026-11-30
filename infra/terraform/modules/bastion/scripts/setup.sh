#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

install -d -m 755 /run/sshd
if ! sshd -t; then
  rm -f /etc/ssh/sshd_config.d/10-weather.conf /etc/systemd/system/ssh.socket.d/10-weather-port.conf
  echo 'invalid sshd config, defaults kept' >&2
  exit 1
fi
systemctl daemon-reload
systemctl restart ssh.socket ssh.service

command -v nft >/dev/null || { apt-get update; apt-get install -y nftables; }
sysctl --system >/dev/null
nft --check --file /etc/nftables.conf
systemctl enable nftables.service
systemctl restart nftables.service

. /etc/os-release
install -d -m 755 /usr/share/keyrings
curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$VERSION_CODENAME.noarmor.gpg" -o /usr/share/keyrings/tailscale-archive-keyring.gpg
curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$VERSION_CODENAME.tailscale-keyring.list" -o /etc/apt/sources.list.d/tailscale.list
apt-get update
apt-get install -y -o Dpkg::Options::=--force-confold tailscale
systemctl daemon-reload
systemctl restart tailscaled.service
systemctl enable weather-tailscale.service
systemctl start --no-block weather-tailscale.service
