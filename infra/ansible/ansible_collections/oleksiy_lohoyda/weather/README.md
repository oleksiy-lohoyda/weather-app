# oleksiy_lohoyda.weather

Configures the Weather Forecast VMs in Google Cloud and AWS and deploys the
application to k3s and to Docker containers.
Terraform creates the VMs; this collection configures them.

## Requirements

- Python packages from `infra/requirements.txt`
- Ansible collections from `infra/ansible/requirements.yml`
- Docker and the `gcloud` CLI on the operator machine
- `~/.config/weather-forecast/local.env` with `PROJECT_ID`, `GOOGLE_APPLICATION_CREDENTIALS` and, for VMs in AWS, `AWS_PROFILE`
- `deployment.json` and `deployment.schema.json` in the same directory

## Run

```bash
cd infra/ansible
set -a; source ~/.config/weather-forecast/local.env; set +a
ansible-playbook oleksiy_lohoyda.weather.site
```

## Content

| Name | Kind | Does |
| --- | --- | --- |
| `cloud_vms` | inventory plugin | running VMs from the config in GCP and AWS, each reached through the bastion of its cloud |
| `site` | playbook | runs all roles in order |
| `validate_config` | role | checks the config against `deployment.schema.json` next to the config |
| `base` | role | package upgrades and base packages |
| `ops_agent` | role | Google Cloud Ops Agent |
| `k3s` | role | k3s of the config version as a server or an agent: the first server starts the cluster, the other servers join it by its address, agents join through the API load balancer; stops on a version change unless run with `--tags k3s_upgrade` |
| `images` | role | builds `fetcher`, `history` and `ui`, tags them by image ID and pushes them to Artifact Registry |
| `cert_manager` | role | cert-manager of the config version and the `letsencrypt` ClusterIssuer that answers DNS-01 challenges through Cloudflare; `site.letsencrypt_staging` picks the staging or the production server |
| `app` | role | runs `history`, `fetcher`, `ui` and, when `site.serve_from` is `k3s`, the Cloudflare Tunnel connector in k3s from plain manifests with `kubernetes.core.k8s`; the database URLs go to a Secret, and `ui` sits behind a Traefik Ingress with a certificate from cert-manager |
| `docker` | role | Docker with the VPC MTU |
| `container` | role | one application container, chosen by `container_service` |
| `database` | role | PGMQ, hstore, migrations, roles and grants |
| `certbot` | role | Let's Encrypt certificate and renewal timer |

The bastion is configured by cloud-init and is not managed here.
