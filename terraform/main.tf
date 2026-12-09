locals {
  required_apis = toset([
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "logging.googleapis.com",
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

resource "random_id" "db_name_suffix" {
  byte_length = 4
}

ephemeral "random_password" "db_password" {
  length      = 48
  lower       = true
  min_lower   = 1
  min_numeric = 1
  min_upper   = 1
  numeric     = true
  special     = false
  upper       = true
}

resource "google_sql_database_instance" "postgres" {
  name                = "shortener-postgres-${random_id.db_name_suffix.hex}"
  project             = var.project_id
  region              = var.region
  database_version    = "POSTGRES_15"
  deletion_protection = false

  settings {
    tier                        = "db-f1-micro"
    edition                     = "ENTERPRISE"
    availability_type           = "ZONAL"
    deletion_protection_enabled = false
    disk_type                   = "PD_SSD"
    disk_size                   = 10
    disk_autoresize             = false

    backup_configuration {
      enabled                        = false
      point_in_time_recovery_enabled = false
    }

    ip_configuration {
      ipv4_enabled = true
      ssl_mode     = "ENCRYPTED_ONLY"
    }
  }

  depends_on = [google_project_service.required]
}

resource "google_sql_database" "shortener" {
  name            = "shortener"
  project         = var.project_id
  instance        = google_sql_database_instance.postgres.name
  deletion_policy = "ABANDON"
}

resource "google_sql_user" "shortener" {
  name                = "shortener"
  project             = var.project_id
  instance            = google_sql_database_instance.postgres.name
  deletion_policy     = "ABANDON"
  password_wo         = ephemeral.random_password.db_password.result
  password_wo_version = local.db_password_generation
}

resource "google_secret_manager_secret_version" "db_password" {
  secret                 = google_secret_manager_secret.db_password.id
  secret_data_wo         = ephemeral.random_password.db_password.result
  secret_data_wo_version = local.db_password_generation

  depends_on = [google_sql_user.shortener]
}

resource "google_project_iam_member" "backend_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.backend.email}"
}
