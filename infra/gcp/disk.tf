# A disposable boot disk can be replaced independently of this single-writer volume.
# Even turning deploy_server back off must preserve the volume and its backups.
resource "google_compute_disk" "state" {
  name     = "${local.name}-state"
  zone     = local.zone
  type     = "pd-balanced"
  size     = var.disk_size_gib
  snapshot = var.state_snapshot != "" ? "projects/${var.project_id}/global/snapshots/${var.state_snapshot}" : null
  labels   = local.labels

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [google_project_service.enabled]
}

resource "google_compute_resource_policy" "snapshots" {
  name   = "${local.name}-daily"
  region = var.region

  snapshot_schedule_policy {
    schedule {
      daily_schedule {
        days_in_cycle = 1
        start_time    = "03:00"
      }
    }

    retention_policy {
      max_retention_days    = 14
      on_source_disk_delete = "KEEP_AUTO_SNAPSHOTS"
    }

    snapshot_properties {
      guest_flush       = false
      labels            = local.labels
      storage_locations = [var.region]
    }
  }

  depends_on = [google_project_service.enabled]
}

resource "google_compute_disk_resource_policy_attachment" "snapshots" {
  name = google_compute_resource_policy.snapshots.name
  zone = local.zone
  disk = google_compute_disk.state.name
}
