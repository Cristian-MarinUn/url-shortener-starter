variable "project_id" {
  description = "Google Cloud project ID where the infrastructure will be created."
  type        = string
  default     = "acortador-nube-2026-c1"
}

variable "region" {
  description = "Google Cloud region for regional resources."
  type        = string
  default     = "us-central1"
}
