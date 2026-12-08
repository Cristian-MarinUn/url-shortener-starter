terraform {
  required_version = ">= 1.11.0, < 2.0.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "= 6.26.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "= 3.7.2"
    }
  }

  backend "gcs" {
    bucket = "tfstate-acortador-nube-2026-c1"
    prefix = "url-shortener-starter"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
