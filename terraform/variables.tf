variable "project" {
  description = "Project name, used in resource names and the Project tag"
  type        = string
  default     = "cdebite-platform"
}

variable "environment" {
  description = "Deployment environment, used in resource names and the Environment tag"
  type        = string

  validation {
    condition     = contains(["production", "staging"], var.environment)
    error_message = "environment must be production or staging."
  }
}

variable "owner" {
  description = "Who owns these resources, used in the Owner tag"
  type        = string
  default     = "alamin"
}

variable "region" {
  description = "AWS region for all resources"
  type        = string
}