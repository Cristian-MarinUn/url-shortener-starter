locals {
  required_apis = toset([
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "serviceusage.googleapis.com",
    "sqladmin.googleapis.com",
  ])

  # Increment together with google_sql_user.password_wo_version and the DB secret version.
  db_password_generation = 1

  # Increment to create and deploy a new shared-secret version.
  shared_secret_generation = 1
}

resource "google_project_service" "required" {
  for_each = local.required_apis

  project                    = var.project_id
  service                    = each.value
  disable_on_destroy         = false
  disable_dependent_services = false
}

resource "google_artifact_registry_repository" "images" {
  project       = var.project_id
  location      = var.region
  repository_id = "url-shortener"
  description   = "Docker images for the URL shortener services."
  format        = "DOCKER"

  depends_on = [google_project_service.required]
}

resource "google_service_account" "frontend" {
  project      = var.project_id
  account_id   = "urlshortener-frontend"
  display_name = "URL shortener frontend runtime"

  depends_on = [google_project_service.required]
}

resource "google_service_account" "backend" {
  project      = var.project_id
  account_id   = "urlshortener-backend"
  display_name = "URL shortener backend runtime"

  depends_on = [google_project_service.required]
}

ephemeral "random_password" "shared_secret" {
  length      = 64
  lower       = true
  min_lower   = 1
  min_numeric = 1
  min_upper   = 1
  numeric     = true
  special     = false
  upper       = true
}

resource "google_secret_manager_secret" "shared_secret" {
  project   = var.project_id
  secret_id = "shared-secret"

  replication {
    auto {}
  }

  depends_on = [google_project_service.required]
}

resource "google_secret_manager_secret_version" "shared_secret" {
  secret                 = google_secret_manager_secret.shared_secret.id
  secret_data_wo         = ephemeral.random_password.shared_secret.result
  secret_data_wo_version = local.shared_secret_generation
}

resource "google_secret_manager_secret" "db_password" {
  project   = var.project_id
  secret_id = "db-password"

  replication {
    auto {}
  }

  depends_on = [google_project_service.required]
}

resource "google_secret_manager_secret_iam_member" "backend_shared_secret" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.shared_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.backend.email}"
}

resource "google_secret_manager_secret_iam_member" "frontend_shared_secret" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.shared_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.frontend.email}"
}

resource "google_secret_manager_secret_iam_member" "backend_db_password" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.db_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.backend.email}"
}
