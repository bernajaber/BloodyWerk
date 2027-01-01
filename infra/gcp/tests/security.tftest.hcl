# All runs are speculative plans. No backend, live credentials or Google calls.
mock_provider "google" {}

variables {
  project_id = "example-werk-test"
}

run "bootstrap_is_private_and_has_no_server_or_managed_services" {
  command = plan

  assert {
    condition = (
      length(google_compute_instance.server) == 0 &&
      length(google_compute_router_nat.server) == 0 &&
      length(google_compute_firewall.iap_https) == 0 &&
      length(google_iap_tunnel_instance_iam_member.https) == 0 &&
      length(google_sql_database_instance.postgres) == 0 &&
      length(google_storage_bucket.blobs) == 0 &&
      length(google_service_account.objects) == 0 &&
      length(google_billing_budget.monthly) == 0
    )
    error_message = "Bootstrap must leave compute, egress, ingress, SQL, GCS and budget alerts off."
  }

  assert {
    condition = (
      !google_compute_network.private.auto_create_subnetworks &&
      google_compute_subnetwork.server.private_ip_google_access &&
      google_artifact_registry_repository.server.docker_config[0].immutable_tags &&
      google_artifact_registry_repository_iam_member.pull.role == "roles/artifactregistry.reader" &&
      output.artifact_registry_repo == "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk"
    )
    error_message = "Use an isolated VPC, private API access and a project-local immutable registry."
  }

  assert {
    condition = (
      output.public_url == "" && output.google_oauth_redirect_uri == null &&
      output.service_url == null && output.iap_tunnel == null &&
      toset(keys(output.secret_ids)) == toset(["operator", "secret-key", "tls-cert", "tls-key"]) &&
      alltrue([for s in google_secret_manager_secret.runtime : s.deletion_protection]) &&
      alltrue([for grant in google_secret_manager_secret_iam_member.read : grant.role == "roles/secretmanager.secretAccessor"])
    )
    error_message = "Create only the expected protected secret shells with per-secret read grants."
  }

  assert {
    condition = (
      google_compute_disk.state.type == "pd-balanced" &&
      google_compute_disk.state.zone == "europe-west1-b" &&
      google_compute_disk_resource_policy_attachment.snapshots.disk == google_compute_disk.state.name &&
      google_compute_resource_policy.snapshots.snapshot_schedule_policy[0].schedule[0].daily_schedule[0].days_in_cycle == 1 &&
      google_compute_resource_policy.snapshots.snapshot_schedule_policy[0].retention_policy[0].max_retention_days == 14 &&
      google_compute_resource_policy.snapshots.snapshot_schedule_policy[0].retention_policy[0].on_source_disk_delete == "KEEP_AUTO_SNAPSHOTS"
    )
    error_message = "The state disk and its daily backups must survive a server shutdown."
  }
}

run "pairing_has_one_private_writer_and_a_loopback_backend" {
  command = plan

  variables {
    deploy_server   = true
    public_url      = "https://werk.example.org:8443/"
    iap_members     = ["group:operators@example.org"]
    container_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/server@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    secret_versions = { operator = 3, secret-key = 1, tls-cert = 5, tls-key = 4 }
  }

  assert {
    condition = (
      length(google_compute_instance.server) == 1 &&
      length(google_compute_instance.server[0].network_interface[0].access_config) == 0 &&
      length(google_compute_instance.server[0].network_interface[0].ipv6_access_config) == 0 &&
      length(google_compute_instance.server[0].attached_disk) == 1 &&
      google_compute_instance.server[0].attached_disk[0].mode == "READ_WRITE" &&
      !google_compute_instance.server[0].attached_disk[0].force_attach &&
      google_compute_instance.server[0].attached_disk[0].device_name == "bloodywerk-state" &&
      google_compute_instance.server[0].shielded_instance_config[0].enable_secure_boot &&
      google_compute_instance.server[0].metadata["block-project-ssh-keys"] == "TRUE"
    )
    error_message = "Only one private, shielded writer can attach the independent state disk."
  }

  assert {
    condition = (
      google_compute_firewall.iap_https[0].source_ranges == toset(["35.235.240.0/20"]) &&
      length(google_compute_firewall.iap_https[0].allow) == 1 &&
      one(google_compute_firewall.iap_https[0].allow).protocol == "tcp" &&
      one(one(google_compute_firewall.iap_https[0].allow).ports) == "8443" &&
      google_iap_tunnel_instance_iam_member.https["group:operators@example.org"].condition[0].expression == "destination.port == 8443" &&
      toset(google_project_iam_custom_role.lookup.permissions) == toset(["compute.instances.get", "compute.instances.list", "compute.projects.get"]) &&
      length(google_project_iam_member.lookup) == 1 &&
      output.public_url == "https://werk.example.org:8443" &&
      output.google_oauth_redirect_uri == null &&
      strcontains(output.iap_tunnel, "--local-host-port=127.0.0.1:8443")
    )
    error_message = "Restrict both firewall and IAP grants to the HTTPS listener."
  }

  assert {
    condition = alltrue([
      for text in [
        "cmp -n", "findmnt -n -o SOURCE", "mountpoint -q /mnt/bloodywerk", "v1:pairing:disk",
        "src=/mnt/bloodywerk/state,dst=/var/lib/bloodywerk", "dst=/run/secrets,readonly",
        "--user 10001:10001 --cap-drop ALL", "--uid-owner 10001", "--security-opt no-new-privileges",
        "BLOODYWERK_HOST=127.0.0.1", "BLOODYWERK_PORT=4317", "BLOODYWERK_TOKEN_FILE=/run/secrets/operator",
        "BLOODYWERK_SIGN_IN='pairing'", "BLOODYWERK_PUBLIC_URL='https://werk.example.org:8443'",
        "healthz?verbose=1", ".signIn == \"pairing\"", ".storage == \"local\"", "BindsTo=bloodywerk.service",
        "fetch_secret 'operator' '3'", "fetch_secret 'secret-key' '1'", "N8N_WERK_SECRET_KEY=$(cat /run/secrets/secret-key)", "listen 8443 ssl", "ssl_protocols TLSv1.2 TLSv1.3",
        "proxy_pass http://127.0.0.1:4317", "proxy_set_header Authorization $http_authorization",
        "proxy_set_header X-Forwarded-For $remote_addr;",
        "access_log off", "proxy_buffering off", "proxy_read_timeout 220s", "docker stop --time 30 bloodywerk",
      ] : strcontains(google_compute_instance.server[0].metadata_startup_script, text)
    ])
    error_message = "The boot contract must protect state, tokens, TLS, streaming and graceful shutdown."
  }

  assert {
    condition = alltrue([
      for text in [
        "BLOODYWERK_TOKEN=", "BLOODYWERK_BIND_BEHIND_TLS_PROXY", "BLOODYWERK_LOGIN_TOKEN", "login.map",
        "BLOODYWERK_GCS_", "BLOODYWERK_DATABASE_", "GOOGLE_CLIENT_", "MCP_OAUTH_CLIENTS", "versions/latest",
        "BLOODYWERK_FOLDERS", "BLOODYWERK_EXTRA_METHODS", "set -x", "0.0.0.0:4317",
      ] : !strcontains(google_compute_instance.server[0].metadata_startup_script, text)
    ])
    error_message = "Pairing must not receive unused credentials, shared project trees or legacy runtime settings."
  }
}

run "named_google_accounts_get_a_login_only_bearer" {
  command = plan

  variables {
    region           = "us-central1"
    zone_suffix      = "a"
    service_name     = "werk-staging"
    deploy_server    = true
    public_url       = "https://staging.example.org:8443/"
    iap_members      = ["user:alice@example.org", "group:team@example.org"]
    container_image  = "us-central1-docker.pkg.dev/example-werk-test/werk-staging/server@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    sign_in          = "google"
    allowed_domains  = ["example.org"]
    allowed_emails   = ["guest+test@example.net"]
    enable_mcp_oauth = true
    secret_versions = {
      operator         = 1, secret-key = 1, tls-cert = 2, tls-key = 2, login = 9,
      google-client-id = 4, google-client-secret = 7, mcp-oauth-clients = 8
    }
  }

  assert {
    condition = (
      output.google_oauth_redirect_uri == "https://staging.example.org:8443/auth/google/callback" &&
      output.secret_ids["google-client-id"] == "werk-staging-google-client-id" &&
      output.secret_ids["login"] == "werk-staging-login" &&
      google_compute_instance.server[0].zone == "us-central1-a" &&
      length(google_iap_tunnel_instance_iam_member.https) == 2 &&
      length(google_secret_manager_secret_iam_member.read) == 7
    )
    error_message = "OAuth redirects, secrets and identities must follow the chosen environment."
  }

  assert {
    condition = alltrue([
      for text in [
        "BLOODYWERK_SIGN_IN='google'", "BLOODYWERK_ALLOWED_DOMAINS='example.org'",
        "BLOODYWERK_ALLOWED_EMAILS='guest+test@example.net'", "fetch_secret 'login' '9'",
        "BLOODYWERK_LOGIN_TOKEN_FILE=/run/secrets/login", "GOOGLE_CLIENT_SECRET=$(cat /run/secrets/google-client-secret)",
        "MCP_OAUTH_CLIENTS=$(cat /run/secrets/mcp-oauth-clients)", "default $http_authorization;",
        "~^GET:/auth/start([?]|$)", "~^GET:/auth/google/callback([?]|$)", "~^POST:/auth/token([?]|$)",
        "proxy_set_header Authorization $upstream_auth;", "test \"$login\" != \"$(cat app/operator)\"",
      ] : strcontains(google_compute_instance.server[0].metadata_startup_script, text)
    ])
    error_message = "Only exact Google sign-in exchanges get the independent login token from tmpfs."
  }
}

run "snapshot_recovery_never_formats_a_disk" {
  command = plan

  variables {
    deploy_server   = true
    state_snapshot  = "recovery-snapshot"
    public_url      = "https://werk.example.org:8443/"
    iap_members     = ["group:operators@example.org"]
    container_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/server@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    secret_versions = { operator = 3, secret-key = 1, tls-cert = 5, tls-key = 4 }
  }

  assert {
    condition = (
      google_compute_disk.state.snapshot == "projects/example-werk-test/global/snapshots/recovery-snapshot" &&
      strcontains(google_compute_instance.server[0].metadata_startup_script, "A restored state disk must already contain an ext4 filesystem") &&
      !strcontains(google_compute_instance.server[0].metadata_startup_script, "mkfs.ext4")
    )
    error_message = "Recovery must never reformat a disk seeded from a snapshot."
  }
}

run "optional_project_budget_warns_before_the_limit" {
  command = plan

  variables {
    billing_account_id = "AAAAAA-BBBBBB-CCCCCC"
    monthly_budget_usd = 50
  }

  assert {
    condition = (
      length(google_billing_budget.monthly) == 1 &&
      google_billing_budget.monthly[0].amount[0].specified_amount[0].units == "50" &&
      toset([for threshold in google_billing_budget.monthly[0].threshold_rules : threshold.threshold_percent]) == toset([0.5, 0.9, 1])
    )
    error_message = "Budget alerts must use the requested USD amount and early warnings."
  }
}
