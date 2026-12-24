# Weather Forecast Architecture

The application runs in Google Cloud on Ubuntu 24.04 VMs, and any VM can be
moved to AWS in the config. It is deployed in two ways by the same playbook:

- in a **k3s** cluster (three servers and an agent), from plain manifests;
- in **Docker containers** on separate `fetcher`, `history` and `ui` VMs.

`site.serve_from` (`k3s` or `vms`) selects which of them receives the public
traffic. PostgreSQL runs on Cloud SQL or in a container on the `db` VM, as set
by `app.database`; k3s works only with Cloud SQL and the `postgres` backend.

A bootstrap script prepares each cloud once. Terraform creates the network,
firewall rules, service accounts, secrets, VMs, bastions, the k3s API load
balancer, the image registry, Cloud SQL, monitoring and the Cloudflare Tunnel.
cloud-init sets up SSH on each VM, and NAT and Tailscale on the bastions, on
first boot. The Ansible collection `oleksiy_lohoyda.weather` in `infra/ansible`
does the rest.

## Components

Addresses are the host numbers from the config in the Google Cloud network
`192.168.56.0/24`; the AWS network is `192.168.57.0/24`.

| Component | Host | Size | Ports | Responsibility |
| --- | --- | --- | --- | --- |
| `bastion` VM, one per cloud in use | 10 + public IP | micro | 22043, udp 41641 | SSH jump host, outbound NAT, Tailscale subnet router |
| `db` VM | 11 | small | 5432, 5672, 6379 | PostgreSQL when `app.database` is `vm`; RabbitMQ and Redis when `app.backend` is `rabbitmq_redis`; not created with `postgres` and `cloudsql` |
| `fetcher` VM | 12 | micro | none open | Python Fetcher and queue worker |
| `history` VM | 13 | small | 8002 | Go API, timers, queue consumer, database writer |
| `ui` VM | 14 | micro | none open | Nginx with TLS, the static UI, proxy of `/api/` to History; `cloudflared` when `site.serve_from` is `vms` |
| `k3s-server-1..3` VMs | 21-23 | medium | 6443, 2379-2380, 10250, udp 8472 | k3s control plane with embedded etcd, tainted so that application pods do not run there |
| `k3s-agent-1` VM | 31 | medium | 10250, udp 8472 | k3s node for the application pods |
| k3s API load balancer | 30 | internal | 6443 | One address of the API of all servers |
| `tf-weather-db` Cloud SQL | peering range | `db-f1-micro` | 5432 | PostgreSQL 18: weather data, jobs, PGMQ queues, preferences; created only when `app.database` is `cloudsql` |
| Artifact Registry | | | | Images of `fetcher`, `history` and `ui` for k3s |

The site is public at `https://<site.domain>` through a Cloudflare Tunnel.
Only the bastions have public addresses; the other VMs reach the internet
through the bastion of their cloud. Cloud SQL has no public address.

## Data flow

Visitors reach the site through Cloudflare. In k3s the path is
Cloudflare Tunnel -> `cloudflared` pod -> Traefik Ingress (TLS) -> `ui` pod.
On the VMs `cloudflared` passes requests to Nginx on the `ui` VM.

The browser sends requests only to Nginx. Nginx serves the static UI and
proxies `/api/` to History. History never calls Fetcher directly.

`WEATHER_BACKEND` selects the queue and preferences store at container startup.
In `rabbitmq_redis` mode the path is:

```text
browser -> Nginx -> History -> RabbitMQ weather.requests
                                      -> Fetcher -> Open-Meteo
                                      <- RabbitMQ weather.responses
                              History -> PostgreSQL
                              History -> browser
```

In `postgres` mode messages travel through PostgreSQL instead:

```text
History -> PGMQ weather_requests -> Fetcher -> Open-Meteo
History <- PGMQ weather_responses <- Fetcher
History -> PostgreSQL weather_snapshots / temperature_history
```

History starts a collection when the page requests it, when the user presses
the collection button, and every 15 minutes. A job has a request ID and type.
History stores its state in PostgreSQL and publishes a durable message.
`POST /api/collect` returns `202 Accepted` with the request ID after RabbitMQ
confirms publication or PostgreSQL commits the job and request together.
The browser polls `GET /api/jobs/<request_id>` until the job is completed or
failed, then loads the saved weather. Fetcher responses are processed
asynchronously and validated before they are stored.

Temperature history uses a second job type. History checks the stored hourly
range at startup and every hour. It requests an initial 30-day backfill or
only missing ranges. Fetcher returns all requested ranges in one response;
History validates and stores the complete response in one transaction.

## Storage

PostgreSQL (database `weather_history`, `app.database_name`) contains:

- `weather_snapshots` for current weather records;
- `temperature_history` for hourly chart points;
- `weather_jobs` for queued, completed and failed jobs, tagged with their backend;
- PGMQ `weather_requests` and `weather_responses` queues in the `pgmq` schema;
- `weather_preferences` with `hstore` key/value preferences and expiry times;
- `schema_migrations` with the migrations already applied by the `database` role.

The `(city, weather_time)` key prevents duplicate current-weather rows. A
repeated collection updates the existing row and its `fetched_at` value.

Cloud SQL does not offer PGMQ as an extension, so the `database` role installs
PGMQ 1.13.0 from its SQL-only script `pgmq.sql`, downloaded with a pinned
checksum, for both databases. It is installed once, when the `pgmq` schema does
not exist yet; upgrading PGMQ needs a manual migration. `hstore` is a supported
Cloud SQL extension. Cloud SQL takes daily automatic backups; the PostgreSQL
container on `db` has none.

RabbitMQ provides durable `weather.requests` and `weather.responses` queues.
Messages are persistent, publisher confirms are enabled, and consumers use
manual acknowledgements. History acknowledges a response only after the
database transaction succeeds. Fetcher acknowledges a request only after its
response is published successfully.

In `postgres` mode PGMQ manages delivery through `send`, `read`, `set_vt` and
`delete`. Fetcher reads one request with a 30-second visibility timeout,
renewed every 10 seconds. Publishing the response and acknowledging the
request happen in one transaction. History reads a response, saves the weather
and job result, and acknowledges the response in one transaction. Failed
transactions leave messages available for retry; job IDs prevent duplicate
results. Idle workers poll once per second.

Redis stores only UI theme preferences in `rabbitmq_redis` mode; `postgres`
mode uses `hstore` values in `weather_preferences` instead. The browser keeps
a random `weather_session` cookie. The cookie and the stored preferences
expire after 30 days and are renewed when preferences are read or saved. A
missing or expired entry returns the default light theme. Redis failure does
not remove weather data from PostgreSQL.

Both application images support both modes. Switching is described in
[BACKENDS.md](BACKENDS.md).

## Configuration

Nothing secret is kept in the repository. `examples/` holds the config with
placeholder values, its schema and a sample `local.env`.

| Where | Content |
| --- | --- |
| `~/.config/weather-forecast/deployment.json` | all non-secret settings: project name and prefix, bootstrap (APIs, Terraform service account roles, state prefix, AWS Terraform user), default cloud, `location`, `network`, firewall rules, service accounts, secret names and their readers, registry, k3s, VPN, VMs, Cloud SQL, site, application settings, monitoring, SSH users and public keys |
| `~/.config/weather-forecast/deployment.schema.json` | JSON Schema of `deployment.json`, checked by the playbook |
| `~/.config/weather-forecast/local.env` (mode `600`) | `PROJECT_ID`, `BILLING_ACCOUNT`, `GOOGLE_APPLICATION_CREDENTIALS` (path to the Terraform key), `TF_VAR_alert_email`, `AWS_PROFILE`, `WEATHER_SSH_KEY`, `WEATHER_SSH_USER` |
| Secret Manager | passwords, the Cloudflare API token and the Tailscale OAuth client secret |

`WEATHER_CONFIG` and `WEATHER_ENV` override the paths for the scripts;
Terraform reads the config from `var.config_path`.

VM settings use defaults with overrides: `vms.defaults` holds the common
values, and each entry in `vms.instances` sets only what differs (host
number, cloud, size, disk size). A VM with `only_for` is
created only when at least one of its settings matches `app`, for example
`{ "database": "vm", "backend": "rabbitmq_redis" }`. A VM's network is the
network of its subnet.

Some settings are optional in the Terraform modules: Cloud SQL defaults to
`ENTERPRISE`, `db-f1-micro`, 10 GB, a `/20` peering range and deletion
protection on, but its `version` must always be set. `role` of a VM (`server`
or `agent`) makes it a k3s node; a VM without it is an ordinary node.

`site` describes the public site: domain, Cloudflare zone, `serve_from`, the VM
with the reverse proxy and Let's Encrypt staging. `k3s` sets the versions of
k3s, cert-manager and the Kubernetes Python client, the namespace, the pod
network and the API load balancer. `app.services` sets the VM and, for
third-party images, the image of each service.

## Bootstrap

`infra/bootstrap/bootstrap.sh` runs once under the operator's own Google
account (`gcloud auth login`) and is safe to repeat. It:

1. creates the project if it does not exist and links the billing account;
2. enables the APIs from `bootstrap.apis`;
3. creates the `terraform` service account and grants it the roles from
   `bootstrap.terraform_sa.roles`;
4. creates the state bucket `<PROJECT_ID>-tfstate` (uniform access, public
   access prevention, versioning) and grants the service account
   `roles/storage.objectAdmin` on it;
5. creates a key for the service account at `GOOGLE_APPLICATION_CREDENTIALS`
   (mode `600`) if the file is missing or empty;
6. runs `terraform init -reconfigure` with the GCS backend under that key; with
   `MIGRATE_STATE=true` it migrates the existing state instead.

Organizations created by Google enforce
`iam.disableServiceAccountKeyCreation`. The constraint has to be turned off for
the project once (Organization Policies) before step 5 can succeed.

## Infrastructure

`infra/terraform/` is the root module. `providers.tf` reads the config once,
sets the project (`TF_VAR_project_id`), region and zone, and declares the GCS
backend. `main.tf` passes the whole config to eleven local modules and wires
their outputs together:

```text
clouds.tf: local.vm_clouds (the cloud of every VM)

network ──► firewall ──security groups──► bastion, vms ◄──emails, instance profiles── service_accounts ──► secrets
network ──► database, load_balancer
bastion ──private IPs──► vms (node cloud-init)
vms ──k3s servers──► load_balancer
dns, monitoring, registry: config only
```

Every module in the root is named by its function. Its `main.tf` only decides
which providers are needed and calls the submodules `gcp/`, `aws/` or
`cloudflare/`, which hold the provider resources.

| Module | Creates |
| --- | --- |
| `network` | `gcp/`: the VPC (with `network.gcp.mtu`) and its subnet; `aws/`: the VPC, internet gateway, bastion and node subnets with their route tables |
| `firewall` | SSH to the bastion from `firewall.admin_ranges`, SSH from the bastion to the nodes, node traffic to the bastion, and `firewall.rules` between VMs of one cloud: network tags in `gcp/`, security groups in `aws/` |
| `service_accounts` | `gcp/`: one service account per entry and its project roles; `aws/`: an IAM role and instance profile per AWS VM with its `aws_policies` |
| `secrets` | `gcp/`: one Secret Manager secret per entry in `secrets` and `secretAccessor` for each listed reader; `aws/`: a Secrets Manager secret for each entry with `aws_copy` and its reader policy; no secret values |
| `bastion` | in every cloud with VMs: the bastion with its public IP, its cloud-init (jump-only SSH, NAT, Tailscale) and the default route of the nodes through it |
| `vms` | cloud-init user data for every VM; `gcp/` and `aws/`: the VMs and their additional disks |
| `dns` | `cloudflare/`: the Cloudflare Tunnel `<prefix>-site`, its route from `site.domain` to Traefik in k3s or to `https://localhost:443` on `ui`, depending on `site.serve_from`, and the proxied CNAME record to the tunnel |
| `monitoring` | `gcp/`: the email notification channel, the log-based metric `<prefix>-nginx-responses`, uptime checks of `/` and `/api/latest`, alerts for CPU, memory, root disk, the 5xx share and uptime, and the `<prefix> overview` dashboard |
| `load_balancer` | `gcp/`, created only when there are k3s servers in Google Cloud: the internal load balancer of the k3s API, its health check and firewall rule |
| `registry` | `gcp/`: the Artifact Registry Docker repository, readable by everyone when `registry.public_read` is `true` |
| `database` | `gcp/`, created only when `app.database` is `cloudsql`: the `VPC_PEERING` address range, the Service Networking connection, the Cloud SQL instance (no public IP, encrypted connections only) and the database |

In Google Cloud each node has the network tag of its own name and the
`via-bastion` tag, which the egress route and firewall rules refer to. Ingress
not allowed by a rule is denied by GCP's implied rule.

Each VM runs under its own service account instead of the default Compute
Engine account. All of them have `roles/logging.logWriter` and
`roles/monitoring.metricWriter`; access to a secret is granted per secret to
the accounts listed in its `accessors`.

Cloud SQL is reached through Private Service Access: Terraform reserves an
internal range in the VPC and connects it to Google's service network before
the instance is created. The instance gets only a private IP from that range
and rejects unencrypted connections. VPC firewall rules do not apply to it;
access is limited by the private network and PostgreSQL passwords. Database
users are not managed by Terraform, so their passwords never reach the state.

Additional disks are listed per VM (`disks`), created as separate resources
and attached as `disk-1`, `disk-2`, … (`/dev/disk/by-id/google-disk-N`).
They are attached but not formatted or mounted.

### First boot (cloud-init)

Each VM receives a cloud-config in its `user-data` metadata. cloud-init runs
it once per VM:

- **users**: Bastion gets only `jump` (no shell, keys of everyone in
  `ssh.public_keys`); nodes get a personal account with sudo for each key;
- **files**: SSH socket on port 22043, sshd settings, and on Bastion the
  nftables NAT rules, `net.ipv4.ip_forward = 1` and the Tailscale service;
- **command**: `scripts/setup.sh` of the `vms` or `bastion` module. It checks the sshd
  configuration (`sshd -t`) before restarting SSH. Bastion enables nftables.

Everything else on the nodes is done by Ansible (see [Deployment](#deployment)).
Bastion accepts only `jump`, so Ansible does not manage it.

Changing the user data of a node does not reconfigure a running VM: recreate it
to apply the change. A bastion is replaced by Terraform when its cloud-init
changes.

### Running Terraform

The state is kept in the bucket `<PROJECT_ID>-tfstate` under the prefix
`weather-forecast`. Terraform works under the `terraform` service account key.
The Cloudflare provider reads its token from the environment, taken from
Secret Manager:

```bash
set -a; source ~/.config/weather-forecast/local.env; set +a
export TF_VAR_project_id=$PROJECT_ID
export CLOUDFLARE_API_TOKEN=$(gcloud secrets versions access latest --secret=tf-weather-cloudflare-api-token)
terraform -chdir=infra/terraform plan
terraform -chdir=infra/terraform apply
```

The secrets are created by Terraform and filled by hand, so on the first run set
`CLOUDFLARE_API_TOKEN` directly.

Outputs: `vm_clouds`, `bastion_ips`, `internal_ips`, `secrets` (full secret
names), `cloudsql`, `k3s_api_address` and `registry`.

## Clouds

The project runs in Google Cloud and AWS from one config and one Terraform
state in GCS.

- `project.cloud` is the default cloud. A VM goes to another cloud with one
  line: `"cloud": "aws"` in `vms.instances.<vm>`.
- The config is grouped by topic, and each topic holds a value per cloud:
  `location.<cloud>` (region and zone, both in Stockholm, the only region the
  AWS account allows), `network.<cloud>` (range
  and MTU) and the VM dictionaries `vms.sizes`, `vms.images` and
  `vms.disk_types`, where every name maps to both clouds, for example
  `micro` → `{ gcp: e2-micro, aws: t3.micro }`. The schema requires a value
  for both clouds.
- An AWS image is not an AMI ID, which differs per region and changes with
  every release, but its owner account and name pattern, for example
  Canonical's `ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*`.
  Terraform takes the newest matching AMI in the region (`data "aws_ami"`);
  `ignore_changes = [ami]` keeps running VMs on the image they were created
  with.
- A VM sets only `host_number`. Its address is that host in the network of
  its cloud, so moving a VM between clouds does not change the config.
- The root module computes only `local.vm_clouds`: the cloud of every VM
  that is created. Every module gets the config and this map and takes what
  it needs from the config where it uses it.
- A bastion `<prefix>-bastion` is created in every cloud that has at least one
  VM by the `bastion` module (`gcp/` and `aws/`). It is not described in the
  config: it uses `vms.defaults`, takes host 10 of its subnet, gets the public
  IP and becomes the default route of the nodes. Its cloud-init (jump-only
  SSH, NAT) lives in the module too.
- Terraform modules are split by function. Each wrapper decides which clouds need its
  resources and calls the `gcp/` and `aws/` submodules only for them.
- In AWS the VPC has a public subnet for the bastion (route to the internet
  gateway) and a private subnet for the nodes (route `0.0.0.0/0` to the
  bastion, which works as a NAT instance with `source_dest_check` off).
  Security groups per VM replace the GCP network tags.
- `bootstrap-aws.sh`, run with an admin profile, creates the IAM user for
  Terraform from `bootstrap.aws_terraform_user`, writes `policy` from the
  config as its only inline policy, detaches every managed policy and saves
  its key in the AWS profile named there. The policy allows EC2 in the AWS
  region, IAM roles and instance profiles named `tf-weather-*` passed only to
  EC2, and Secrets Manager secrets named `tf-weather-*`. Terraform and the
  inventory plugin use the user through `AWS_PROFILE`.
- The inventory plugin `cloud_vms` finds VMs in Compute Engine and in EC2 by
  the `Name` tag, sets the host variable `cloud` and reaches every node
  through the bastion of its cloud.
- Monitoring, the registry, the k3s API load balancer, secrets and Cloud SQL
  stay in Google Cloud. A secret with
  `aws_copy` also gets an empty AWS Secrets Manager secret of the same name,
  readable by the AWS roles of its `accessors`.

### VPN between the clouds (Tailscale)

Every bastion is a Tailscale subnet router. On first boot it installs
Tailscale and starts `weather-tailscale.service`, which reads the OAuth client
secret named in `vpn.tailscale.auth_secret` (Secret Manager in Google Cloud,
Secrets Manager in AWS, through the bastion's own service account or role)
and runs `tailscale up` with `ephemeral=true&preauthorized=true`, the tag
`vpn.tailscale.tag`, `--advertise-routes=<network of its cloud>`,
`--accept-routes` and `--snat-subnet-routes=false`. Until the secret has a
value the service retries every 30 seconds. The key is never written to
cloud-init or the Terraform state.

The tailnet policy (edited in the Tailscale admin console) owns the tag,
auto-approves both networks as routes and allows traffic between them.

- Routes: when VMs run in both clouds, each VPC routes the network of the
  other cloud to its bastion (`google_compute_route` for `via-bastion`,
  `aws_route` in the nodes route table).
- nftables on the bastion accepts traffic from `tailscale0` to its own
  network, clamps the TCP MSS on `tailscale0` and masquerades only traffic
  that leaves both private networks, so VMs see each other's real addresses.
- Firewall: a rule from `firewall.rules` whose source VM is in the other
  cloud allows that VM's address (`/32`, from `host_number`); UDP
  `vpn.tailscale.port` is open on both bastions for direct connections.
- A change of the bastion cloud-init replaces the bastion
  (`replace_triggered_by` in Google Cloud, `user_data_replace_on_change` in
  AWS); the ephemeral node of the old bastion leaves the tailnet by itself.

## Network and access

| Rule | From | To | Port |
| --- | --- | --- | --- |
| `ext-ssh-bastion` | `firewall.admin_ranges` (operator address) | `bastion` | tcp 22043 |
| `ext-tailscale` | everyone | `bastion` | udp 41641 |
| `int-egress-gateway` | `via-bastion` | `bastion` | all |
| `int-ssh-nodes` | `bastion` | `via-bastion` | tcp 22043 |
| `int-postgres` | `history`, `fetcher` | `db` | tcp 5432 |
| `int-rabbitmq` | `history`, `fetcher` | `db` | tcp 5672 |
| `int-redis` | `history` | `db` | tcp 6379 |
| `int-history-api` | `ui` | `history` | tcp 8002 |
| `int-k3s-api` | k3s nodes | k3s servers | tcp 6443 |
| `int-k3s-etcd` | k3s servers | k3s servers | tcp 2379, 2380 |
| `int-k3s-kubelet` | k3s nodes | k3s nodes | tcp 10250 |
| `int-k3s-flannel` | k3s nodes | k3s nodes | udp 8472 |
| `int-k3s-health-check` | Google health check ranges | k3s servers | tcp 6443 |

Visitors reach the site through Cloudflare Tunnel. `cloudflared` in k3s
or on `ui` connects out to Cloudflare, so requests pass the Cloudflare Web Application
Firewall and need no open inbound port. Ansible reads the tunnel token from
the Cloudflare API on each run, so it is not stored in the Terraform state.
nginx takes the visitor address from `CF-Connecting-IP` for requests from the
pod network in k3s and from `127.0.0.1` on `ui`, so rate limits and logs use the real client IP.
The Cloudflare API token needs the `Account / Cloudflare Tunnel / Edit`
permission.

No web port is open to the internet. Nodes send outbound traffic through the
route `0.0.0.0/0` (priority 800 in Google Cloud) to the bastion of their cloud,
which masquerades it with nftables. Traffic to Cloud SQL uses the more specific peering route and does not
pass through Bastion.

SSH always goes through Bastion:

```text
operator -> jump@<bastion public IP>:22043 -> <user>@<node private IP>:22043
```

- Bastion accepts only `jump`, password login is disabled, sessions are
  disabled (`MaxSessions 0`, `PermitTTY no`), and forwarding is limited to
  port 22043 (`PermitOpen *:22043`). It cannot be used as an internet proxy or
  to reach the metadata server.
- Nodes accept only the personal accounts and only from Bastion's address.
- Project-wide SSH keys are blocked on every VM.

Example `~/.ssh/config`:

```text
Host gcp-tf-bastion
    HostName <bastion public IP>
    User jump

Host gcp-tf-history
    HostName 192.168.56.13
    ProxyJump gcp-tf-bastion

Host gcp-tf-*
    User <your login from ssh.public_keys>
    Port 22043
    IdentityFile ~/.ssh/weather_vm
    IdentitiesOnly yes
```

After VMs are recreated, update Bastion's address and remove the old host
keys with `ssh-keygen -R <ip>`.

## Deployment

Run from `infra/ansible`, which holds `ansible.cfg`:

```bash
set -a; source ~/.config/weather-forecast/local.env; set +a
ansible-playbook oleksiy_lohoyda.weather.site
```

The operator's machine needs Docker (membership in the `docker` group),
`gcloud`, the Python packages from `infra/requirements.txt` and the Ansible
collections from `infra/ansible/requirements.yml`.
The run is idempotent: a repeated run with no changes reports `changed=0`.

**Inventory.** The plugin `oleksiy_lohoyda.weather.cloud_vms` reads the config
and lists the running VMs named `<prefix>-<vm>` from Compute Engine and EC2, using
`GOOGLE_APPLICATION_CREDENTIALS`, `PROJECT_ID` and `AWS_PROFILE` from
`local.env`. It does
not read the Terraform state. Hosts get the names from `vms.instances`; nodes
are in the group `node`, k3s nodes also in `k3s` and `k3s_<role>`, and are reached on port `ssh.port` through `jump` on
Bastion. It also sets `cloudsql_private_ip` when the Cloud SQL instance
exists. `WEATHER_CONFIG` and `WEATHER_SSH_KEY` override the config and key
paths.

**Config.** The playbook loads the config with `vars_files`; the roles pick
their values in `defaults`. There are no `group_vars`.

**Roles**, in the order of `playbooks/site.yml`:

1. `validate_config` checks the config against `deployment.schema.json`
   from the same directory as the config and stops the run on an error.
2. `base` upgrades packages and installs the base packages.
3. `ops_agent` installs the Google Cloud Ops Agent on the VMs in Google Cloud.
4. `k3s` installs k3s of the config version, one server at a time. The first
   server starts the cluster with embedded etcd, the others join it by its
   address, and the agent joins through the API load balancer. A version that
   differs from the config stops the run unless it is started with
   `--tags k3s_upgrade`.
5. `docker`, on the VMs outside k3s, installs `docker.io` and sets its MTU from
   the network of the VM's cloud.
6. `container` runs one service per call: `postgres`, `rabbitmq`, `redis`,
   `fetcher`, `history`, `ui` and `cloudflared`. A service runs on
   `app.services.<name>.vm`, or on `site.vm` by default. With `image` in the
   config or the role the image is pulled on the VM; otherwise it is built
   locally from its source directory, tagged with its image ID and copied to
   the VM only when that tag is missing there. `command` in the config replaces
   the default command. A service that the selected modes do not use is
   removed; its volume is kept.
7. `database` runs on `db` (`vm` mode, through the PostgreSQL socket) or on the
   first k3s server (`cloudsql` mode, `sslmode=require` with the `postgres`
   password, set with `gcloud sql users set-password` only when the login
   fails). It installs PGMQ if the `pgmq` schema is missing, creates `hstore`,
   applies each migration once (recorded in `schema_migrations`), and sets the
   `weather_app` and `weather_fetcher` roles and privileges. In `cloudsql` mode
   this happens in the last play, after the containers on the VMs.
8. `certbot` on `ui` gets a Let's Encrypt certificate for `site.domain` with
   the DNS-01 challenge through the Cloudflare API, only when it is missing
   from the `weather-letsencrypt` volume. With `site.letsencrypt_staging: true`
   it uses the staging CA under a separate certificate name. The systemd timer
   `weather-certbot-renew.timer` renews it daily when needed and reloads Nginx.
9. `images` builds `fetcher`, `history` and `ui` on the operator's machine, tags
   them with their image ID and pushes them to Artifact Registry.
10. `cert_manager` installs cert-manager in k3s and the `letsencrypt`
    ClusterIssuer, which answers DNS-01 challenges through Cloudflare.
11. `app` applies the manifests of `history`, `fetcher` and `ui` with
    `kubernetes.core.k8s`, puts the database URLs in a Kubernetes Secret and
    exposes `ui` through a Traefik Ingress with a cert-manager certificate. It
    runs `cloudflared` when `site.serve_from` is `k3s` and removes it otherwise.
    It stops the run unless `app.database` is `cloudsql` and `app.backend` is
    `postgres`.

Database URLs use `sslmode=require` for Cloud SQL and `sslmode=disable` for
`db`, whose traffic stays inside the private networks. A container is replaced only when its
image, environment or run arguments change, and restarted when its
configuration file changes. Containers use host networking and
`restart_policy: unless-stopped`.

Files on the VMs are stored under `/etc/weather-forecast/`. Environment files,
`cloudflare.ini` and `redis.conf` have mode `600`. Ansible reads the secrets
with `gcloud` under the operator's account. Secrets:

| Secret (`tf-weather-…`) | Used by | Readers in Secret Manager |
| --- | --- | --- |
| `postgres-admin-password` | Ansible, database maintenance (`cloudsql` mode) | operator only |
| `db-password` | History (`weather_app`) | `history` |
| `fetcher-db-password` | Fetcher (`weather_fetcher`, `postgres` mode) | `fetcher` |
| `rabbitmq-password` | RabbitMQ, History, Fetcher (`rabbitmq_redis` mode) | `db`, `history`, `fetcher` |
| `redis-password` | Redis, History (`rabbitmq_redis` mode) | `db`, `history` |
| `cloudflare-api-token` | Certbot on `ui`, cert-manager, Terraform, Ansible for the tunnel token | `ui` |
| `tailscale-auth-key` | Tailscale on the bastions; also in AWS Secrets Manager | `bastion` |

Values are added by hand (`gcloud secrets versions add <name> --data-file=-`
or the console) and never pass through Terraform. Passwords must contain at
least 16 characters from `A-Z a-z 0-9 . _ ~ -`, so they fit into connection
URLs without escaping.

PostgreSQL, RabbitMQ and Redis data on `db` live in Docker volumes on its boot
disk, so recreating or removing that VM deletes them.

## Logs

Containers use Docker's default logging, read with
`ssh gcp-tf-<vm> 'sudo docker logs <container>'`. cloud-init output is in
`/var/log/cloud-init-output.log` on each VM. The Ops Agent on every node sends
system logs and metrics to Cloud Logging and Cloud Monitoring. nginx on `ui`
writes its logs to `/var/log/weather-nginx`, and the Ops Agent sends them to
Cloud Logging with the HTTP status in `httpRequest.status`. logrotate rotates
them daily and keeps 7 days. The nginx metric and the 5xx alert use these logs,
so they cover only the `ui` VM; the uptime checks cover the public site.

Pod logs are read on a k3s server with
`sudo k3s kubectl -n weather logs deploy/<name>`. They are not sent to Cloud
Logging.

The `container` role waits for `/health` of `history` and `fetcher` after a
start: `history` answers 200 only when PostgreSQL responds, `fetcher` only
when its queue worker is connected. The other containers are checked by their
port.

## Source layout

```text
services/
  fetcher/                Python Fetcher, tests
  history/                Go History service
  ui/public/              Static HTML, CSS, JavaScript
  postgres/               PostgreSQL image with PGMQ, migrations/
infra/
  requirements.txt        Python packages of the operator machine
  bootstrap/              bootstrap.sh, bootstrap-aws.sh
  terraform/              Root module
    modules/
      network/  firewall/  service_accounts/  secrets/  bastion/  vms/
      load_balancer/  registry/  database/  dns/  monitoring/
  ansible/                ansible.cfg, inventory/, requirements.yml, collection oleksiy_lohoyda.weather
    ansible_collections/oleksiy_lohoyda/weather/
      plugins/inventory/  cloud_vms
      playbooks/          site.yml
      roles/              validate_config, base, ops_agent, k3s, docker, container, database,
                          certbot, images, cert_manager, app
examples/                 Sample config, JSON Schema, local.env
docs/                     Project documentation
```

From the project root, run Python tests with
`.venv/bin/python -m pytest services/fetcher/tests`. For Go, change to
`services/history/`, then run `go test ./...` and
`go build -o bin/history ./cmd/history`. Local startup uses
`python -m fetcher` from `services/fetcher/` and `go run ./cmd/history` from
`services/history/`, with the chosen backend environment configured.
History's default local UI directory is `../ui/public`; deployed History
containers use `HISTORY_SERVE_UI=false` and a separate Nginx.
