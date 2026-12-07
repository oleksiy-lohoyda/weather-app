data "cloudflare_zone" "site" {
  filter = {
    name = var.config.site.dns_zone
  }
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "site" {
  account_id = data.cloudflare_zone.site.account.id
  name       = "${var.config.project.prefix}-site"
  config_src = "cloudflare"
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "site" {
  account_id = data.cloudflare_zone.site.account.id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.site.id

  config = {
    ingress = [
      {
        hostname = var.config.site.domain
        service = (var.config.site.serve_from == "k3s"
          ? "https://traefik.kube-system.svc.cluster.local:443"
        : "https://localhost:443")
        origin_request = {
          origin_server_name = var.config.site.domain
          no_tls_verify      = var.config.site.letsencrypt_staging
        }
      },
      {
        service = "http_status:404"
      },
    ]
  }
}

resource "cloudflare_dns_record" "site" {
  zone_id = data.cloudflare_zone.site.zone_id
  name    = var.config.site.domain
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.site.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
}
