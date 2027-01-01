mock_provider "google" {}

variables {
  project_id      = "example-werk-test"
  deploy_server   = true
  public_url      = "https://werk.example.org:8443"
  iap_members     = ["user:alice@example.org"]
  secret_versions = { operator = 1, secret-key = 1, tls-cert = 1, tls-key = 1 }
  container_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/server@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
}

run "no_image" {
  command = plan
  variables { container_image = "" }
  expect_failures = [var.container_image]
}

run "mutable_tag" {
  command = plan
  variables { container_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/server:latest" }
  expect_failures = [var.container_image]
}

run "unrelated_image_repository" {
  command = plan
  variables { container_image = "europe-west1-docker.pkg.dev/other-test-project/bloodywerk/server@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" }
  expect_failures = [var.container_image]
}

run "untrusted_image_argument" {
  command = plan
  variables { container_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/server@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef' --privileged '" }
  expect_failures = [var.container_image]
}

run "missing_https_origin" {
  command = plan
  variables { public_url = "" }
  expect_failures = [var.public_url]
}

run "unencrypted_origin" {
  command = plan
  variables { public_url = "http://werk.example.org:8443" }
  expect_failures = [var.public_url]
}

run "userinfo_and_path" {
  command = plan
  variables { public_url = "https://user@werk.example.org:8443/auth?test" }
  expect_failures = [var.public_url]
}

run "public_iap_grant" {
  command = plan
  variables { iap_members = ["allUsers"] }
  expect_failures = [var.iap_members]
}

run "no_named_operator" {
  command = plan
  variables { iap_members = [] }
  expect_failures = [var.iap_members]
}

run "no_private_tls_key" {
  command = plan
  variables { secret_versions = { operator = 1, secret-key = 1, tls-cert = 1 } }
  expect_failures = [var.secret_versions]
}

run "no_floating_or_invalid_version" {
  command = plan
  variables { secret_versions = { operator = 0, secret-key = 1, tls-cert = 1.5, tls-key = 1 } }
  expect_failures = [var.secret_versions]
}

run "unused_login_secret_in_pairing_mode" {
  command = plan
  variables { secret_versions = { operator = 1, secret-key = 1, tls-cert = 1, tls-key = 1, login = 1 } }
  expect_failures = [var.secret_versions]
}

run "test_login_forbidden" {
  command = plan
  variables { sign_in = "local" }
  expect_failures = [var.sign_in]
}

run "pairing_cannot_claim_account_separation" {
  command = plan
  variables { allowed_domains = ["example.org"] }
  expect_failures = [var.sign_in]
}

run "google_requires_allowlist" {
  command = plan
  variables {
    sign_in         = "google"
    secret_versions = { operator = 1, secret-key = 1, tls-cert = 1, tls-key = 1, login = 1, google-client-id = 1, google-client-secret = 1 }
  }
  expect_failures = [var.sign_in]
}

run "google_rejects_wildcard_and_multiline_configuration" {
  command = plan
  variables {
    sign_in         = "google"
    allowed_domains = ["*.example.org"]
    allowed_emails  = ["alice@example.org\nother"]
    secret_versions = { operator = 1, secret-key = 1, tls-cert = 1, tls-key = 1, login = 1, google-client-id = 1, google-client-secret = 1 }
  }
  expect_failures = [var.allowed_domains, var.allowed_emails]
}

run "gcs_is_not_a_posix_mount" {
  command = plan
  variables { storage = "gcs-fuse" }
  expect_failures = [var.storage]
}

run "postgres_needs_pinned_proxy" {
  command = plan
  variables {
    sign_in         = "google"
    allowed_domains = ["example.org"]
    storage         = "postgres"
    secret_versions = { operator = 1, secret-key = 1, tls-cert = 1, tls-key = 1, login = 1, google-client-id = 1, google-client-secret = 1 }
  }
  expect_failures = [var.sql_proxy_image]
}

run "disk_mode_forbids_unused_proxy" {
  command = plan
  variables { sql_proxy_image = "europe-west1-docker.pkg.dev/example-werk-test/bloodywerk/cloud-sql-proxy@sha256:abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789" }
  expect_failures = [var.sql_proxy_image]
}

run "disk_minimum" {
  command = plan
  variables { disk_size_gib = 0 }
  expect_failures = [var.disk_size_gib]
}

run "budget_must_be_positive" {
  command = plan
  variables { monthly_budget_usd = -1 }
  expect_failures = [var.monthly_budget_usd]
}

run "cross_project_snapshot" {
  command = plan
  variables { state_snapshot = "projects/foreign-example/global/snapshots/test" }
  expect_failures = [var.state_snapshot]
}

run "unsafe_service_name" {
  command = plan
  variables {
    deploy_server   = false
    container_image = ""
    service_name    = "werk bad-name"
  }
  expect_failures = [var.service_name]
}

run "oversized_service_account_id" {
  command = plan
  variables {
    deploy_server   = false
    container_image = ""
    service_name    = "an-excessively-long-deployment-name"
  }
  expect_failures = [var.service_name]
}


run "pairing_requires_a_local_registry" {
  command = plan
  variables { storage = "gcs" }
  expect_failures = [var.storage]
}
