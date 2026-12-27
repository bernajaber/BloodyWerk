locals {
  # Pin numeric Secret Manager revisions. The startup script contains references
  # only, and Terraform replaces the VM on a change to any part of this contract.
  startup_script = templatefile("${path.module}/templates/startup.sh.tftpl", {
    sign_in = var.sign_in
    storage = var.storage == "disk" ? "local" : var.storage
    prepare = templatefile("${path.module}/templates/prepare.sh.tftpl", {
      project       = var.project_id
      name          = local.name
      host          = local.hostname
      image         = var.container_image
      registry      = local.registry
      versions      = { for name in local.secret_names : name => lookup(var.secret_versions, name, 0) }
      google_login  = local.google_login
      mcp_oauth     = var.enable_mcp_oauth
      layout        = var.storage == "disk" ? "v1:${var.sign_in}:disk" : "v1:${var.sign_in}:${var.storage}:${var.project_id}:${var.region}:${local.name}"
      postgres      = local.use_postgres
      database_user = urlencode(local.db_user)
      proxy_image   = var.sql_proxy_image
      gcs           = local.use_gcs
      restoring     = var.state_snapshot != ""
    })
    server = templatefile("${path.module}/templates/server.sh.tftpl", {
      image        = var.container_image
      public_url   = local.public_url
      sign_in      = var.sign_in
      domains      = join(",", sort(tolist(var.allowed_domains)))
      emails       = join(",", sort(tolist(var.allowed_emails)))
      google_login = local.google_login
      mcp_oauth    = var.enable_mcp_oauth
      postgres     = local.use_postgres
      gcs          = local.use_gcs
      bucket       = local.bucket_name
    })
    nginx = templatefile("${path.module}/templates/nginx.conf.tftpl", {
      host         = local.hostname
      google_login = local.google_login
    })
    postgres     = local.use_postgres
    proxy_image  = var.sql_proxy_image
    connection   = "${var.project_id}:${var.region}:${local.db_instance}"
    gcs          = local.use_gcs
    token_helper = templatefile("${path.module}/templates/refresh.sh.tftpl", { object_user = local.object_user })
  })
}

resource "google_compute_instance" "server" {
  count                     = var.deploy_server ? 1 : 0
  name                      = "${local.name}-server"
  machine_type              = var.machine_type
  allow_stopping_for_update = true
  zone                      = local.zone
  labels                    = local.labels

  boot_disk {
    auto_delete = true
    initialize_params {
      image = "projects/debian-cloud/global/images/family/debian-12"
      type  = "pd-balanced"
      size  = 20
    }
  }

  attached_disk {
    source       = google_compute_disk.state.id
    device_name  = "bloodywerk-state"
    mode         = "READ_WRITE"
    force_attach = false
  }

  network_interface {
    subnetwork = google_compute_subnetwork.server.id
    stack_type = "IPV4_ONLY"
  }

  service_account {
    email  = google_service_account.host.email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    block-project-ssh-keys   = "TRUE"
    enable-oslogin           = "TRUE"
    disable-legacy-endpoints = "TRUE"
    serial-port-enable       = "FALSE"
  }

  # Deliberately destroy the old VM first. Two writers and force-attach are unsafe.
  metadata_startup_script = local.startup_script

  depends_on = [
    google_compute_router_nat.server,
    google_compute_disk_resource_policy_attachment.snapshots,
    google_secret_manager_secret_iam_member.read,
    google_artifact_registry_repository_iam_member.pull,
    google_project_iam_member.sql,
    google_sql_database.server,
    google_sql_user.server,
    google_service_account_iam_member.mint,
    google_storage_bucket_iam_member.objects,
    google_storage_bucket_iam_member.replace_heads,
  ]
}
