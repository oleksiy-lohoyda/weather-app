terraform {
  required_version = ">= 1.5"

  backend "gcs" {}

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.8"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.27.0"
    }
  }
}

locals {
  config   = jsondecode(file(var.config_path))
  location = local.config.location
}

provider "google" {
  project = var.project_id
  region  = local.location.gcp.region
  zone    = local.location.gcp.zone
}

provider "aws" {
  region = local.location.aws.region

  default_tags {
    tags = {
      project = local.config.project.prefix
    }
  }
}

provider "cloudflare" {}
