# ---------------------------------------------------------------------------
# Construcción de imágenes con Cloud Build (fase 5)
#
# - Cuenta de servicio propia para Cloud Build, con mínimo privilegio.
# - Bucket de staging propio: gcloud builds submit sube ahí el código y no crea
#   el bucket "<proyecto>_cloudbuild" por fuera de Terraform.
# - La etiqueta de cada imagen es un hash del código del servicio: es fija
#   (nunca "latest") y cambia solo si cambia el código, lo que dispara un
#   build nuevo y una revisión nueva de Cloud Run.
# ---------------------------------------------------------------------------

locals {
  registry = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"

  # Archivos que entran en cada imagen (los tests no).
  service_files = {
    for svc in ["backend", "frontend"] : svc => sort([
      for f in fileset("${path.module}/../app/${svc}", "**") : f
      if !startswith(f, "tests/") && !strcontains(f, "__pycache__") && !startswith(f, ".pytest_cache/")
    ])
  }

  image_tags = {
    for svc, files in local.service_files : svc => substr(sha1(join("", concat(
      [filesha1("${path.module}/../app/cloudbuild.yaml")],
      [for f in files : "${f}:${filesha1("${path.module}/../app/${svc}/${f}")}"]
    ))), 0, 12)
  }

  images = {
    for svc, tag in local.image_tags : svc => "${local.registry}/${svc}:${tag}"
  }
}

resource "google_service_account" "build" {
  project      = var.project_id
  account_id   = "urlshortener-build"
  display_name = "URL shortener Cloud Build"

  depends_on = [google_project_service.required]
}

resource "google_storage_bucket" "build_staging" {
  project                     = var.project_id
  name                        = "${var.project_id}-build-staging"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true

  # El código subido solo sirve para el build; se borra a los 7 días.
  lifecycle_rule {
    condition {
      age = 7
    }
    action {
      type = "Delete"
    }
  }
}

# Cloud Build lee el código que se subió al bucket de staging (solo ese bucket).
resource "google_storage_bucket_iam_member" "build_staging_reader" {
  bucket = google_storage_bucket.build_staging.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.build.email}"
}

# Cloud Build sube las imágenes (solo a este repositorio).
resource "google_artifact_registry_repository_iam_member" "build_writer" {
  project    = var.project_id
  location   = google_artifact_registry_repository.images.location
  repository = google_artifact_registry_repository.images.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.build.email}"
}

# Cloud Build escribe los logs del build en Cloud Logging.
resource "google_project_iam_member" "build_log_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.build.email}"
}

# Ejecuta "gcloud builds submit" desde la máquina de quien hace el apply.
# Solo corre al crear el recurso o cuando cambia la etiqueta (el código).
resource "terraform_data" "image" {
  for_each = local.images

  triggers_replace = [each.value]

  provisioner "local-exec" {
    working_dir = "${path.module}/../app/${each.key}"
    command     = "gcloud builds submit . --project=${var.project_id} --region=${var.region} --config=../cloudbuild.yaml --substitutions=_IMAGE=${each.value} --service-account=${google_service_account.build.id} --gcs-source-staging-dir=gs://${google_storage_bucket.build_staging.name}/source --quiet"
  }

  depends_on = [
    google_storage_bucket_iam_member.build_staging_reader,
    google_artifact_registry_repository_iam_member.build_writer,
    google_project_iam_member.build_log_writer,
  ]
}
