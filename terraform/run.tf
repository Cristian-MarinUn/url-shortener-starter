# ---------------------------------------------------------------------------
# Servicios en Cloud Run (fase 5)
#
# Backend: cuenta urlshortener-backend, conexión a Cloud SQL por socket Unix
# (/cloudsql/<connection name>), DB_PASSWORD y SHARED_SECRET desde Secret
# Manager. Es público pero exige la cabecera X-Shared-Secret (README, sección 2).
#
# Frontend: cuenta urlshortener-frontend, SHARED_SECRET desde Secret Manager y
# BACKEND_URL tomado de la URL del backend, sin copiarla a mano.
#
# Los secretos se fijan a la versión que creó Terraform: si se rota un secreto,
# cambia la versión y Cloud Run crea una revisión nueva que la toma.
# ---------------------------------------------------------------------------

resource "google_cloud_run_v2_service" "backend" {
  name                = "urlshortener-backend"
  project             = var.project_id
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.backend.email

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.postgres.connection_name]
      }
    }

    containers {
      image = local.images["backend"]

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }

      env {
        name  = "DB_HOST"
        value = "/cloudsql/${google_sql_database_instance.postgres.connection_name}"
      }
      env {
        name  = "DB_NAME"
        value = google_sql_database.shortener.name
      }
      env {
        name  = "DB_USER"
        value = google_sql_user.shortener.name
      }
      env {
        name = "DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = google_secret_manager_secret_version.db_password.version
          }
        }
      }
      env {
        name = "SHARED_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.shared_secret.secret_id
            version = google_secret_manager_secret_version.shared_secret.version
          }
        }
      }

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

      # El backend crea su tabla al arrancar: si la base no responde, la
      # revisión no recibe tráfico.
      startup_probe {
        initial_delay_seconds = 5
        period_seconds        = 5
        timeout_seconds       = 3
        failure_threshold     = 12
        http_get {
          path = "/health"
        }
      }
    }
  }

  depends_on = [
    terraform_data.image,
    google_secret_manager_secret_iam_member.backend_db_password,
    google_secret_manager_secret_iam_member.backend_shared_secret,
    google_project_iam_member.backend_cloudsql_client,
  ]
}

resource "google_cloud_run_v2_service" "frontend" {
  name                = "urlshortener-frontend"
  project             = var.project_id
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.frontend.email

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    containers {
      image = local.images["frontend"]

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }

      env {
        name  = "BACKEND_URL"
        value = google_cloud_run_v2_service.backend.uri
      }
      env {
        name = "SHARED_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.shared_secret.secret_id
            version = google_secret_manager_secret_version.shared_secret.version
          }
        }
      }

      startup_probe {
        period_seconds    = 5
        timeout_seconds   = 3
        failure_threshold = 6
        http_get {
          path = "/health"
        }
      }
    }
  }

  depends_on = [
    terraform_data.image,
    google_secret_manager_secret_iam_member.frontend_shared_secret,
  ]
}

# Ambos servicios son públicos. El backend se protege con X-Shared-Secret.
resource "google_cloud_run_v2_service_iam_member" "backend_public" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "frontend_public" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.frontend.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
