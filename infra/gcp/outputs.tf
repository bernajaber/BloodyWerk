output "artifact_registry_repo" {
  description = "Push the server and any required Cloud SQL Auth Proxy image here."
  value       = local.repository
}

output "secret_ids" {
  description = "Secret names for out-of-band version creation. No secret values are read by Terraform."
  value       = { for name, secret in google_secret_manager_secret.runtime : name => secret.secret_id }
}

output "public_url" {
  description = "Canonical HTTPS origin for clients with an authenticated tunnel."
  value       = local.public_url
}

output "service_url" {
  description = "Configured endpoint when the private VM is enabled. Check /healthz separately."
  value       = var.deploy_server ? local.public_url : null
}

output "google_oauth_redirect_uri" {
  description = "Register this exact callback for Google account sign-in."
  value       = local.google_login && local.public_url != "" ? "${local.public_url}/auth/google/callback" : null
}

output "state_disk" {
  description = "Persistent state disk retained across VM replacements."
  value       = { name = google_compute_disk.state.name, zone = local.zone }
}

output "iap_tunnel" {
  description = "Run on the client after deployment. Resolve the configured hostname to 127.0.0.1 locally."
  value       = var.deploy_server ? "gcloud compute start-iap-tunnel ${local.name}-server 8443 --project=${var.project_id} --zone=${local.zone} --local-host-port=127.0.0.1:8443" : null
}

output "blobs_bucket" {
  description = "Private versioned bucket, if configured."
  value       = one(google_storage_bucket.blobs[*].name)
}

output "cloud_sql_connection_name" {
  description = "Private Cloud SQL connection name, if configured."
  value       = one(google_sql_database_instance.postgres[*].connection_name)
}

output "cloud_sql_iam_user" {
  description = "PostgreSQL IAM login requiring a one-time database grant before deploying the server."
  value       = one(google_sql_user.server[*].name)
}
