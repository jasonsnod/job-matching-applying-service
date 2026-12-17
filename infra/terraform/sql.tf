resource "google_sql_database_instance" "main" {
  name                = "jobsvc-pg"
  database_version    = "POSTGRES_16"
  region              = var.region
  deletion_protection = true

  settings {
    # Shared-core tiers (db-f1-micro) are only offered on the Enterprise edition,
    # and new Postgres 16 instances may otherwise default to Enterprise Plus.
    edition           = "ENTERPRISE"
    tier              = var.db_tier
    availability_type = "ZONAL"

    disk_type             = "PD_SSD"
    disk_size             = 10
    disk_autoresize       = true
    disk_autoresize_limit = 20

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = false
      backup_retention_settings {
        retained_backups = 7
      }
    }

    # Public IP with NO authorized networks: only reachable through the
    # Cloud SQL connector/Auth Proxy, which requires IAM (roles/cloudsql.client).
    ip_configuration {
      ipv4_enabled = true
      ssl_mode     = "ENCRYPTED_ONLY"
    }
  }

  depends_on = [google_project_service.enabled]
}

resource "google_sql_database" "jobs" {
  name     = "jobs"
  instance = google_sql_database_instance.main.name
}

resource "random_password" "db_app" {
  length  = 32
  special = false
}

resource "google_sql_user" "app" {
  name     = "app"
  instance = google_sql_database_instance.main.name
  password = random_password.db_app.result
}
