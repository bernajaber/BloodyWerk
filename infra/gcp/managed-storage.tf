# These identifiers are deterministic so bootstrap can advertise the SQL role and
# object store before a VM exists. Neither is a password or a service-account key.
locals {
  db_instance   = "${local.name}-pg"
  db_user       = "${local.name}-host@${var.project_id}.iam"
  bucket_name   = "bw-${substr(sha256("${var.project_id}/${local.name}"), 0, 24)}-objects"
  object_prefix = "projects/_/buckets/${local.bucket_name}/objects/bloodywerk/v1/"
  object_user   = "${local.name}-objects@${var.project_id}.iam.gserviceaccount.com"
}

resource "google_compute_global_address" "sql" {
  count         = local.use_postgres ? 1 : 0
  name          = "${local.name}-sql-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 20
  network       = google_compute_network.private.id
  depends_on    = [google_compute_subnetwork.server]
}

resource "google_service_networking_connection" "sql" {
  count                   = local.use_postgres ? 1 : 0
  network                 = google_compute_network.private.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.sql[0].name]
}

resource "google_sql_database_instance" "postgres" {
  count               = local.use_postgres ? 1 : 0
  name                = local.db_instance
  database_version    = "POSTGRES_17"
  region              = var.region
  deletion_protection = var.deletion_protection

  settings {
    edition                     = "ENTERPRISE"
    tier                        = var.db_tier
    availability_type           = "ZONAL"
    disk_type                   = "PD_SSD"
    disk_size                   = 20
    disk_autoresize             = true
    deletion_protection_enabled = var.deletion_protection
    user_labels                 = local.labels

    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.private.id
      ssl_mode        = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      start_time                     = "03:00"
      transaction_log_retention_days = 7

      backup_retention_settings {
        retained_backups = 14
      }
    }
  }

  lifecycle {
    # Let Cloud SQL retain any automatic growth.
    ignore_changes = [settings[0].disk_size]
  }

  depends_on = [google_service_networking_connection.sql]
}

resource "google_sql_database" "server" {
  count           = local.use_postgres ? 1 : 0
  name            = "bloodywerk"
  instance        = google_sql_database_instance.postgres[0].name
  deletion_policy = "ABANDON"
}

resource "google_sql_user" "server" {
  count           = local.use_postgres ? 1 : 0
  name            = local.db_user
  instance        = google_sql_database_instance.postgres[0].name
  type            = "CLOUD_IAM_SERVICE_ACCOUNT"
  deletion_policy = "ABANDON"
  depends_on      = [google_service_account.host]
}

resource "google_project_iam_member" "sql" {
  for_each = local.use_postgres ? toset(["roles/cloudsql.client", "roles/cloudsql.instanceUser"]) : toset([])
  project  = var.project_id
  member   = "serviceAccount:${google_service_account.host.email}"
  role     = each.key
}

resource "google_storage_bucket" "blobs" {
  count                       = local.use_gcs ? 1 : 0
  name                        = local.bucket_name
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false
  labels                      = local.labels

  versioning {
    enabled = true
  }

  # Never expire live data. Keep at least three newer generations AND 30 days
  # before retiring old versions of frequently rewritten account documents.
  lifecycle_rule {
    condition {
      with_state                 = "ARCHIVED"
      num_newer_versions         = 3
      days_since_noncurrent_time = 30
    }
    action {
      type = "Delete"
    }
  }

  depends_on = [google_project_service.enabled]
}

# Only a short-lived token for this object-only identity reaches the container.
resource "google_service_account" "objects" {
  count        = local.use_gcs ? 1 : 0
  account_id   = "${local.name}-objects"
  display_name = "Bloodywerk object access for ${local.name}"
  depends_on   = [google_project_service.enabled]
}

resource "google_project_iam_custom_role" "objects" {
  count       = local.use_gcs ? 1 : 0
  role_id     = "${replace(local.name, "-", "_")}_objects"
  title       = "Bloodywerk object access for ${local.name}"
  permissions = ["storage.objects.get", "storage.objects.create"]
  depends_on  = [google_project_service.enabled]
}

resource "google_storage_bucket_iam_member" "objects" {
  count  = local.use_gcs ? 1 : 0
  bucket = google_storage_bucket.blobs[0].name
  member = "serviceAccount:${google_service_account.objects[0].email}"
  role   = google_project_iam_custom_role.objects[0].name

  condition {
    title      = "bloodywerk_v1_objects"
    expression = "resource.name.startsWith('${local.object_prefix}')"
  }
}

# GCS-only storage also needs permission to replace generation-matched mutable
# heads. Keep immutable object bytes and the format marker outside this grant.
resource "google_project_iam_custom_role" "replace_heads" {
  count       = var.storage == "gcs" ? 1 : 0
  role_id     = "${replace(local.name, "-", "_")}_replace_heads"
  title       = "Bloodywerk registry and index replacement for ${local.name}"
  permissions = ["storage.objects.delete"]
  depends_on  = [google_project_service.enabled]
}

resource "google_storage_bucket_iam_member" "replace_heads" {
  count  = var.storage == "gcs" ? 1 : 0
  bucket = google_storage_bucket.blobs[0].name
  member = "serviceAccount:${google_service_account.objects[0].email}"
  role   = google_project_iam_custom_role.replace_heads[0].name

  condition {
    title      = "mutable_registry_and_account_indexes"
    expression = "resource.name == '${local.object_prefix}registry.json' || (resource.name.startsWith('${local.object_prefix}accounts/') && resource.name.endsWith('/index.json'))"
  }
}

resource "google_project_iam_custom_role" "mint" {
  count       = local.use_gcs ? 1 : 0
  role_id     = "${replace(local.name, "-", "_")}_object_tokens"
  title       = "Bloodywerk object access tokens for ${local.name}"
  permissions = ["iam.serviceAccounts.getAccessToken"]
  depends_on  = [google_project_service.enabled]
}

resource "google_service_account_iam_member" "mint" {
  count              = local.use_gcs ? 1 : 0
  service_account_id = google_service_account.objects[0].name
  role               = google_project_iam_custom_role.mint[0].name
  member             = "serviceAccount:${google_service_account.host.email}"
}
