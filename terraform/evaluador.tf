# ---------------------------------------------------------------------------
# Acceso del evaluador (README, sección 5) — fase 7
#
# Exactamente dos roles. google_project_iam_member añade un binding sin pisar
# los demás miembros del rol. Nunca secretAccessor, editor ni owner.
# ---------------------------------------------------------------------------

locals {
  evaluator = "user:vdrestrepot@unal.edu.co"
}

resource "google_project_iam_member" "evaluator_viewer" {
  project = var.project_id
  role    = "roles/viewer"
  member  = local.evaluator
}

resource "google_project_iam_member" "evaluator_project_deleter" {
  project = var.project_id
  role    = "roles/resourcemanager.projectDeleter"
  member  = local.evaluator
}
