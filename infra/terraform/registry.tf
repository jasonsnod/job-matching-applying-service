resource "google_artifact_registry_repository" "images" {
  location      = var.region
  repository_id = "jobsvc"
  format        = "DOCKER"
  description   = "Job search service images"

  # Keep storage cost near zero: keep the 5 newest, delete anything older than 30 days.
  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"
    most_recent_versions {
      keep_count = 5
    }
  }

  cleanup_policies {
    id     = "delete-old"
    action = "DELETE"
    condition {
      older_than = "2592000s"
    }
  }

  depends_on = [google_project_service.enabled]
}
