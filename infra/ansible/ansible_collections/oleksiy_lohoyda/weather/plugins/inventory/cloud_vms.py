from __future__ import annotations

DOCUMENTATION = r"""
name: cloud_vms
author: Oleksiy Lohoyda (@oleksiy-lohoyda)
short_description: Weather Forecast VMs from Google Cloud and AWS
description:
  - Places every VM from C(vms.instances) in its cloud, C(vms.instances.<vm>.cloud) or C(project.cloud).
  - Adds every running VM named C({prefix}-{vm}), from Compute Engine or from EC2 by the C(Name) tag.
  - Puts nodes in the group C(node) and in a group per cloud. Each node is reached through the bastion C({prefix}-bastion) of its cloud.
  - Puts a VM with C(role) in the groups C(k3s) and C(k3s_<role>), and sets C(k3s_api_address) from C(k3s.load_balancer.host_number).
  - Sets the host variable C(cloud) and C(cloudsql_private_ip) when the Cloud SQL instance C({prefix}-db) exists.
  - Uses GOOGLE_APPLICATION_CREDENTIALS for Google Cloud and the AWS profile from AWS_PROFILE for AWS.
options:
  plugin:
    description: Name of this plugin.
    required: true
    choices: [oleksiy_lohoyda.weather.cloud_vms]
  project:
    description: Google Cloud project ID.
    required: true
    env:
      - name: PROJECT_ID
  config_path:
    description: Deployment config.
    type: path
    default: ~/.config/weather-forecast/deployment.json
    env:
      - name: WEATHER_CONFIG
  ssh_key:
    description: Private SSH key.
    type: path
    default: ~/.ssh/weather_vm
    env:
      - name: WEATHER_SSH_KEY
requirements:
  - google-auth
  - boto3 when a VM is in AWS
"""

import ipaddress
import json

import google.auth
from google.auth.transport.requests import AuthorizedSession
from ansible.plugins.inventory import BaseInventoryPlugin


def gcp_instances(http, project):
    pages = http.get(
        f"https://compute.googleapis.com/compute/v1/projects/{project}/aggregated/instances",
        params={"filter": 'status = "RUNNING"', "maxResults": 500},
    )
    pages.raise_for_status()
    return {
        instance["name"]: {
            "private_ip": instance["networkInterfaces"][0]["networkIP"],
            "public_ip": next(iter(instance["networkInterfaces"][0].get("accessConfigs", [])), {}).get("natIP"),
        }
        for zone in pages.json().get("items", {}).values()
        for instance in zone.get("instances", [])
    }


def aws_instances(region, names):
    import boto3

    pages = boto3.client("ec2", region_name=region).get_paginator("describe_instances").paginate(
        Filters=[
            {"Name": "tag:Name", "Values": names},
            {"Name": "instance-state-name", "Values": ["running"]},
        ]
    )
    return {
        tag["Value"]: {"private_ip": instance["PrivateIpAddress"], "public_ip": instance.get("PublicIpAddress")}
        for page in pages
        for reservation in page["Reservations"]
        for instance in reservation["Instances"]
        for tag in instance.get("Tags", [])
        if tag["Key"] == "Name"
    }


class InventoryModule(BaseInventoryPlugin):
    NAME = "oleksiy_lohoyda.weather.cloud_vms"

    def parse(self, inventory, loader, path, cache=True):
        super().parse(inventory, loader, path, cache)
        self._read_config_data(path)
        project = self.get_option("project")
        key = self.get_option("ssh_key")
        with open(self.get_option("config_path")) as file:
            config = json.load(file)
        prefix = config["project"]["prefix"]

        vm_clouds = {
            name: vm.get("cloud", config["project"]["cloud"]) for name, vm in config["vms"]["instances"].items()
        }
        clouds = set(vm_clouds.values())

        credentials, _ = google.auth.default(scopes=["https://www.googleapis.com/auth/cloud-platform"])
        http = AuthorizedSession(credentials)
        running = {"gcp": gcp_instances(http, project) if "gcp" in clouds else {}}
        if "aws" in clouds:
            names = [f"{prefix}-{name}" for name, cloud in vm_clouds.items() if cloud == "aws"] + [f"{prefix}-bastion"]
            running["aws"] = aws_instances(config["location"]["aws"]["region"], names)

        ssh = config["ssh"]
        options = "-o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30"
        bastions = {
            cloud: running[cloud].get(f"{prefix}-bastion", {}).get("public_ip") for cloud in clouds
        }

        self.inventory.add_group("node")
        for cloud in clouds:
            self.inventory.add_group(cloud)
        roles = {vm["role"] for vm in config["vms"]["instances"].values() if "role" in vm}
        if roles:
            self.inventory.add_group("k3s")
        for role in roles:
            self.inventory.add_group(f"k3s_{role}")
        for name, cloud in vm_clouds.items():
            instance = running[cloud].get(f"{prefix}-{name}")
            if instance is None or bastions[cloud] is None:
                continue
            self.inventory.add_host(name, group="node")
            self.inventory.add_host(name, group=cloud)
            self.inventory.set_variable(name, "cloud", cloud)
            role = config["vms"]["instances"][name].get("role")
            if role:
                self.inventory.add_host(name, group="k3s")
                self.inventory.add_host(name, group=f"k3s_{role}")
            self.inventory.set_variable(name, "ansible_host", instance["private_ip"])
            self.inventory.set_variable(name, "ansible_port", ssh["port"])
            self.inventory.set_variable(name, "ansible_ssh_private_key_file", key)
            self.inventory.set_variable(
                name,
                "ansible_ssh_common_args",
                f"{options} -o ProxyCommand='ssh -i {key} {options} -p {ssh['port']} -W %h:%p {ssh['jump_user']}@{bastions[cloud]}'",
            )

        if "k3s" in config:
            network = ipaddress.ip_network(config["network"]["gcp"]["cidr"])
            self.inventory.set_variable(
                "all", "k3s_api_address", str(network[config["k3s"]["load_balancer"]["host_number"]])
            )

        cloudsql = http.get(f"https://sqladmin.googleapis.com/v1/projects/{project}/instances/{prefix}-db")
        addresses = cloudsql.json().get("ipAddresses", []) if cloudsql.ok else []
        self.inventory.set_variable(
            "all", "cloudsql_private_ip", next((a["ipAddress"] for a in addresses if a["type"] == "PRIVATE"), None)
        )
