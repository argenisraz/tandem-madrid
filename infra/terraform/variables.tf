variable "subscription_id" {
  description = "Azure subscription ID (az account show --query id -o tsv)"
  type        = string
}

variable "location" {
  description = "Azure region for every resource"
  type        = string
  default     = "spaincentral"
}

variable "name" {
  description = "Base name for the resources"
  type        = string
  default     = "tandem"
}

variable "api_image" {
  description = "API image on Docker Hub, with a version tag (never latest)"
  type        = string
}

variable "app_version" {
  description = "Version shown on the page (APP_VERSION)"
  type        = string
  default     = "1.0"
}

variable "github_repo" {
  description = "Repo allowed to deploy through GitHub Actions (OIDC). Format: owner@owner-id/repo@repo-id"
  type        = string
  default     = ""
}
