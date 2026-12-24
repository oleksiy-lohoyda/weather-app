# Weather App

A small weather service for Uzhhorod on a full DevOps setup: Terraform for
Google Cloud and AWS, an Ansible collection, a k3s cluster and a Cloudflare
Tunnel. It collects data from [Open-Meteo](https://open-meteo.com/), stores the
history and shows it as cards, an hourly chart and a table.

Built during the UA Academy DevOps course. The cloud environment is currently
shut down, so there is no live demo.

## Architecture

```mermaid
flowchart LR
    user([Browser]) --> cf[Cloudflare Tunnel]
    subgraph k3s[k3s cluster]
        cf --> traefik[Traefik + TLS]
        traefik --> ui[UI<br/>Nginx]
        ui -->|/api| history[History<br/>Go]
        fetcher[Fetcher<br/>Python]
    end
    history <--> db[(Cloud SQL<br/>PostgreSQL + PGMQ)]
    fetcher <-->|queues| db
    fetcher --> meteo[Open-Meteo API]
```

History never calls Fetcher directly: they exchange jobs through a queue in
PostgreSQL. The same images can use RabbitMQ and Redis instead, and the
application can also run in Docker containers on separate VMs.

## Highlights

- **Two clouds, one config.** A VM moves between Google Cloud and AWS with one
  line; the networks are connected through Tailscale.
- **Nothing exposed but the bastions.** The site is served through a Cloudflare
  Tunnel, SSH goes through a jump-only bastion, Cloud SQL has only a private IP.
- **k3s with three servers**, embedded etcd and an internal load balancer for
  the API; certificates come from cert-manager.
- **Secrets stay out of Git and the Terraform state**: they live in Secret
  Manager and are filled by hand.
- **Reliable jobs**: with PGMQ, the result and the queue acknowledgement are
  saved in one transaction.
- **Monitoring as code**: uptime checks, alerts and a dashboard in Terraform.

## Stack

| Area | Tools |
| --- | --- |
| Services | Go, Python (FastAPI), Nginx, plain HTML/CSS/JavaScript |
| Data | PostgreSQL 18, PGMQ, hstore; optional RabbitMQ and Redis |
| Infrastructure | Terraform, Google Cloud, AWS, Cloudflare, Tailscale |
| Configuration | Ansible collection with a custom inventory plugin, cloud-init |
| Runtime | k3s, Traefik, cert-manager, Docker, Artifact Registry |

## Repository

```text
services/    fetcher (Python), history (Go), ui (static), postgres (image, migrations)
infra/       bootstrap scripts, Terraform modules, Ansible collection
examples/    config, its JSON Schema and environment variables
docs/        architecture and backend documentation
```

## Tests

```bash
(cd services/history && go test ./...)

python3 -m venv .venv
.venv/bin/pip install -r services/fetcher/requirements-dev.txt
.venv/bin/python -m pytest services/fetcher/tests
```

Integration tests need a disposable database, see
[BACKENDS.md](docs/BACKENDS.md#integration-tests).

## Deployment

The real config stays outside the repository, in `~/.config/weather-forecast/`.
Start from the examples and replace the placeholder values; the settings are
described in [ARCHITECTURE.md](docs/ARCHITECTURE.md#configuration):

```bash
mkdir -p ~/.config/weather-forecast
cp -n examples/deployment.schema.json ~/.config/weather-forecast/
cp -n examples/deployment.example.json ~/.config/weather-forecast/deployment.json
cp -n examples/local.env.example ~/.config/weather-forecast/local.env
chmod 600 ~/.config/weather-forecast/local.env
```

This creates paid cloud resources. The order is:

1. `infra/bootstrap/bootstrap.sh`, and `bootstrap-aws.sh` when AWS is used;
2. `terraform -chdir=infra/terraform apply`, then add the secret values;
3. `ansible-playbook oleksiy_lohoyda.weather.site` from `infra/ansible`.

## Documentation

- [Architecture](docs/ARCHITECTURE.md): components, network, clouds, deployment
- [Backends](docs/BACKENDS.md): PostgreSQL or RabbitMQ with Redis, Cloud SQL or a VM

## License

[MIT](LICENSE)
