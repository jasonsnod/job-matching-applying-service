output "wif_provider" {
  description = "Set as GitHub repo variable WIF_PROVIDER"
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "deployer_sa" {
  description = "Set as GitHub repo variable DEPLOYER_SA"
  value       = google_service_account.deployer.email
}

output "pipeline_sa" {
  value = google_service_account.pipeline.email
}

output "sql_connection_name" {
  value = google_sql_database_instance.main.connection_name
}

output "image_repo" {
  value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"
}
