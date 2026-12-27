terraform {
  required_version = ">= 1.9.0, < 2.0.0"

  # Supply a private, versioned bucket and a unique prefix at init time.
  backend "gcs" {}

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

provider "google" {
  project               = var.project_id
  region                = var.region
  zone                  = "${var.region}-${var.zone_suffix}"
  user_project_override = true
  billing_project       = var.project_id
}
