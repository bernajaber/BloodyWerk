mock_provider "google" {}

variables {
  project_id      = "example-werk-test"
  deploy_server   = true
  public_url      = "https://werk.example.org:8443"
  iap_members     = ["user:alice@example.org"]
  sign_in         = "google"
  allowed_domains = ["example.org"]
  secret_versions = { operator = 1, secret-key = 1, tls-cert = 1, tls-key = 1, login = 1, google-client-id = 1, google-client-secret = 1 }
  container_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/server@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
}

run "managed_bootstrap_supports_database_grants_before_first_boot" {
  command = plan

  variables {
    deploy_server   = false
    container_image = ""
    secret_versions = {}
    storage         = "postgres-gcs"
  }

  assert {
    condition = (
      length(google_compute_instance.server) == 0 &&
      length(google_storage_bucket.blobs) == 1 &&
      length(google_sql_database_instance.postgres) == 1 &&
      output.cloud_sql_iam_user == "bloodywerk-host@example-werk-test.iam" &&
      google_sql_user.server[0].type == "CLOUD_IAM_SERVICE_ACCOUNT" &&
      google_sql_database.server[0].name == "bloodywerk" &&
      length(google_secret_manager_secret.runtime) == 6
    )
    error_message = "Provision private managed stores and a passwordless SQL identity before deploying the VM."
  }
}

run "private_managed_sync_preserves_posix_state_and_least_privilege" {
  command = plan

  variables {
    storage         = "postgres-gcs"
    sql_proxy_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/cloud-sql-proxy@sha256:abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789"
  }

  assert {
    condition = (
      google_sql_database_instance.postgres[0].database_version == "POSTGRES_17" &&
      google_sql_database_instance.postgres[0].deletion_protection &&
      google_sql_database_instance.postgres[0].settings[0].deletion_protection_enabled &&
      google_sql_database_instance.postgres[0].settings[0].backup_configuration[0].point_in_time_recovery_enabled &&
      google_sql_database_instance.postgres[0].settings[0].backup_configuration[0].backup_retention_settings[0].retained_backups == 14 &&
      !google_sql_database_instance.postgres[0].settings[0].ip_configuration[0].ipv4_enabled &&
      google_sql_database_instance.postgres[0].settings[0].ip_configuration[0].ssl_mode == "ENCRYPTED_ONLY" &&
      length(google_service_networking_connection.sql) == 1 &&
      one(google_sql_database_instance.postgres[0].settings[0].database_flags).name == "cloudsql.iam_authentication" &&
      one(google_sql_database_instance.postgres[0].settings[0].database_flags).value == "on" &&
      toset(keys(google_project_iam_member.sql)) == toset(["roles/cloudsql.client", "roles/cloudsql.instanceUser"])
    )
    error_message = "Require private IAM-authenticated PostgreSQL with encrypted connections, protection and recovery."
  }

  assert {
    condition = (
      google_storage_bucket.blobs[0].uniform_bucket_level_access &&
      google_storage_bucket.blobs[0].public_access_prevention == "enforced" &&
      !google_storage_bucket.blobs[0].force_destroy &&
      google_storage_bucket.blobs[0].versioning[0].enabled &&
      one(google_storage_bucket.blobs[0].lifecycle_rule[0].condition).with_state == "ARCHIVED" &&
      one(google_storage_bucket.blobs[0].lifecycle_rule[0].condition).days_since_noncurrent_time == 30 &&
      !strcontains(output.blobs_bucket, var.project_id) &&
      google_service_account.host.account_id != google_service_account.objects[0].account_id &&
      length(google_storage_bucket_iam_member.replace_heads) == 0 &&
      strcontains(google_storage_bucket_iam_member.objects[0].condition[0].expression, "/objects/bloodywerk/v1/") &&
      toset(google_project_iam_custom_role.objects[0].permissions) == toset(["storage.objects.get", "storage.objects.create"]) &&
      toset(google_project_iam_custom_role.mint[0].permissions) == toset(["iam.serviceAccounts.getAccessToken"])
    )
    error_message = "Store immutable objects privately with no list or delete authority in PostgreSQL mode."
  }

  assert {
    condition = alltrue([
      for text in [
        ".storage == \"postgres-gcs\"", "v1:google:postgres-gcs", "--auto-iam-authn --private-ip --address 127.0.0.1 --port 5432",
        "postgres://bloodywerk-host%40example-werk-test.iam@127.0.0.1:5432/bloodywerk?sslmode=disable",
        "BLOODYWERK_DATABASE_URL_FILE=/run/secrets/db", "BLOODYWERK_GCS_ACCESS_TOKEN_FILE=/run/secrets/oauth",
        "BLOODYWERK_GCS_BUCKET='${output.blobs_bucket}'", "bloodywerk-objects@example-werk-test.iam.gserviceaccount.com:generateAccessToken",
        "OnUnitActiveSec=15min", "mv -f \"$path\" /run/bloodywerk/app/oauth",
        "src=/mnt/bloodywerk/state,dst=/var/lib/bloodywerk",
      ] : strcontains(google_compute_instance.server[0].metadata_startup_script, text)
    ])
    error_message = "Managed data must use host-local IAM proxy and refreshed scoped credentials alongside the state disk."
  }
}

run "gcs_only_can_conditionally_replace_indexes" {
  command = plan

  variables {
    storage = "gcs"
  }

  assert {
    condition = (
      length(google_sql_database_instance.postgres) == 0 &&
      length(google_project_iam_member.sql) == 0 &&
      toset(google_project_iam_custom_role.objects[0].permissions) == toset(["storage.objects.get", "storage.objects.create"]) &&
      toset(google_project_iam_custom_role.replace_heads[0].permissions) == toset(["storage.objects.delete"]) &&
      strcontains(google_storage_bucket_iam_member.replace_heads[0].condition[0].expression, "registry.json") &&
      strcontains(google_storage_bucket_iam_member.replace_heads[0].condition[0].expression, "resource.name.endsWith('/index.json')") &&
      strcontains(google_compute_instance.server[0].metadata_startup_script, "BLOODYWERK_GCS_ACCESS_TOKEN_FILE") &&
      !strcontains(google_compute_instance.server[0].metadata_startup_script, "BLOODYWERK_DATABASE_URL") &&
      !strcontains(google_compute_instance.server[0].metadata_startup_script, "bloodywerk-sql.service")
    )
    error_message = "GCS-only operation requires replacement permission for generation-checked registry and index writes."
  }
}

run "postgres_only_never_mints_object_tokens" {
  command = plan

  variables {
    storage         = "postgres"
    sql_proxy_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/cloud-sql-proxy@sha256:abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789"
  }

  assert {
    condition = (
      length(google_storage_bucket.blobs) == 0 &&
      length(google_service_account.objects) == 0 &&
      length(google_service_account_iam_member.mint) == 0 &&
      strcontains(google_compute_instance.server[0].metadata_startup_script, "BLOODYWERK_DATABASE_URL_FILE") &&
      !strcontains(google_compute_instance.server[0].metadata_startup_script, "BLOODYWERK_GCS_") &&
      !strcontains(google_compute_instance.server[0].metadata_startup_script, "generateAccessToken")
    )
    error_message = "PostgreSQL alone must need neither an object store nor a token minting grant."
  }
}
