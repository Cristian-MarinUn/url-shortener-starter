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
