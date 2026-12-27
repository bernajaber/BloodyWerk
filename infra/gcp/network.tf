# No default VPC, public address, SSH rule, public invoker or direct HTTP ingress.
resource "google_compute_network" "private" {
  name                    = "${local.name}-private"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
  depends_on              = [google_project_service.enabled]
}

resource "google_compute_subnetwork" "server" {
  name                     = "${local.name}-server"
  network                  = google_compute_network.private.id
  region                   = var.region
  ip_cidr_range            = "10.84.0.0/24"
  private_ip_google_access = true
  stack_type               = "IPV4_ONLY"
}

# Debian package mirrors, OAuth exchanges and other outbound HTTPS need egress.
resource "google_compute_router" "server" {
  count   = var.deploy_server ? 1 : 0
  name    = "${local.name}-router"
  network = google_compute_network.private.id
  region  = var.region
}

resource "google_compute_router_nat" "server" {
  count                              = var.deploy_server ? 1 : 0
  name                               = "${local.name}-egress"
  router                             = google_compute_router.server[0].name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.server.id
    source_ip_ranges_to_nat = ["PRIMARY_IP_RANGE"]
  }
}

resource "google_compute_firewall" "iap_https" {
  count                   = var.deploy_server ? 1 : 0
  name                    = "${local.name}-iap-https"
  network                 = google_compute_network.private.name
  direction               = "INGRESS"
  source_ranges           = ["35.235.240.0/20"] # IAP TCP forwarding
  target_service_accounts = [google_service_account.host.email]

  allow {
    protocol = "tcp"
    ports    = ["8443"]
  }
}

resource "google_iap_tunnel_instance_iam_member" "https" {
  for_each = var.deploy_server ? var.iap_members : toset([])
  instance = google_compute_instance.server[0].name
  zone     = local.zone
  role     = "roles/iap.tunnelResourceAccessor"
  member   = each.key

  condition {
    title      = "https_only"
    expression = "destination.port == 8443"
  }

  # A replacement can keep its name while receiving a new numeric instance ID.
  lifecycle {
    replace_triggered_by = [google_compute_instance.server[0].instance_id]
  }
}

# gcloud's TCP tunnel command looks up the target VM. Keep this project dedicated
# since Compute Engine discovery permissions expose resource metadata.
resource "google_project_iam_custom_role" "lookup" {
  role_id     = "${replace(local.name, "-", "_")}_tunnel_lookup"
  title       = "Bloodywerk tunnel discovery for ${local.name}"
  permissions = ["compute.instances.get", "compute.instances.list", "compute.projects.get"]
  depends_on  = [google_project_service.enabled]
}

resource "google_project_iam_member" "lookup" {
  for_each = var.deploy_server ? var.iap_members : toset([])
  project  = var.project_id
  role     = google_project_iam_custom_role.lookup.name
  member   = each.key
}
