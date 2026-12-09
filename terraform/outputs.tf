output "artifact_registry_repository" {
  description = "Regional Docker repository for the application images."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"
}

output "frontend_service_account_email" {
  description = "Runtime service account email for the frontend Cloud Run service."
  value       = google_service_account.frontend.email
}

output "backend_service_account_email" {
  description = "Runtime service account email for the backend Cloud Run service."
  value       = google_service_account.backend.email
}

output "cloud_sql_connection_name" {
  description = "Cloud SQL instance connection name for the backend Unix socket."
  value       = google_sql_database_instance.postgres.connection_name
}

output "backend_url" {
  description = "Public URL of the backend Cloud Run service (requires X-Shared-Secret)."
  value       = google_cloud_run_v2_service.backend.uri
}

output "frontend_url" {
  description = "Public URL of the frontend; goes in ENTREGA.yaml."
  value       = google_cloud_run_v2_service.frontend.uri
}

output "images" {
  description = "Container images deployed, with their fixed tags."
  value       = local.images
}
