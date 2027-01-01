locals {
  name         = var.service_name
  zone         = "${var.region}-${var.zone_suffix}"
  labels       = { app = local.name, managed_by = "terraform" }
  registry     = "${var.region}-docker.pkg.dev"
  repository   = "${local.registry}/${var.project_id}/${local.name}"
  public_url   = trimsuffix(var.public_url, "/")
  hostname     = trimsuffix(trimprefix(local.public_url, "https://"), ":8443")
  google_login = var.sign_in == "google"
  use_postgres = contains(["postgres", "postgres-gcs"], var.storage)
  use_gcs      = contains(["postgres-gcs", "gcs"], var.storage)

  secret_names = toset(concat(
    ["operator", "secret-key", "tls-cert", "tls-key"],
    local.google_login ? ["login", "google-client-id", "google-client-secret"] : [],
    var.enable_mcp_oauth ? ["mcp-oauth-clients"] : [],
  ))

  apis = toset(concat(
    [
      "artifactregistry.googleapis.com",
      "cloudresourcemanager.googleapis.com",
      "compute.googleapis.com",
      "iam.googleapis.com",
      "iap.googleapis.com",
      "secretmanager.googleapis.com",
    ],
    local.use_postgres ? ["sqladmin.googleapis.com", "servicenetworking.googleapis.com"] : [],
    local.use_gcs ? ["storage.googleapis.com", "iamcredentials.googleapis.com"] : [],
    var.billing_account_id != "" ? ["billingbudgets.googleapis.com"] : [],
  ))
}

resource "google_project_service" "enabled" {
  for_each           = local.apis
  service            = each.value
  disable_on_destroy = false
}

resource "google_artifact_registry_repository" "server" {
  location      = var.region
  repository_id = local.name
  format        = "DOCKER"
  description   = "Digest-pinned Bloodywerk runtime images"
  labels        = local.labels

  docker_config {
    immutable_tags = true
  }

  depends_on = [google_project_service.enabled]
}

resource "google_service_account" "host" {
  account_id   = "${local.name}-host"
  display_name = "Bloodywerk VM for ${local.name}"
  depends_on   = [google_project_service.enabled]
}

resource "google_artifact_registry_repository_iam_member" "pull" {
  location   = var.region
  repository = google_artifact_registry_repository.server.repository_id
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.host.email}"
}

# Deliberately no version resources or version data sources. Secret bytes never enter plans.
resource "google_secret_manager_secret" "runtime" {
  for_each            = local.secret_names
  secret_id           = "${local.name}-${each.key}"
  labels              = local.labels
  deletion_protection = var.deletion_protection

  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }

  depends_on = [google_project_service.enabled]
}

resource "google_secret_manager_secret_iam_member" "read" {
  for_each  = google_secret_manager_secret.runtime
  secret_id = each.value.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.host.email}"
}

data "google_project" "budget" {
  count      = var.billing_account_id == "" ? 0 : 1
  project_id = var.project_id
  depends_on = [google_project_service.enabled]
}

resource "google_billing_budget" "monthly" {
  count           = var.billing_account_id == "" ? 0 : 1
  billing_account = var.billing_account_id
  display_name    = "${local.name}-monthly-budget"

  budget_filter {
    projects = ["projects/${data.google_project.budget[0].number}"]
  }

  amount {
    specified_amount {
      currency_code = "USD"
      units         = tostring(var.monthly_budget_usd)
    }
  }

  dynamic "threshold_rules" {
    for_each = [0.5, 0.9, 1]
    content {
      threshold_percent = threshold_rules.value
    }
  }

  depends_on = [google_project_service.enabled]
}
