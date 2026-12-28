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

variable "allowed_ip_cidr" {
  description = "Public IP allowed to reach Redshift, as x.x.x.x/32"
  type        = string
}

variable "redshift_base_capacity" {
  description = "Base Redshift Serverless capacity in RPUs"
  type        = number
  default     = 4
}

variable "redshift_max_capacity" {
  description = "Maximum capacity the workgroup may scale to, in RPUs"
  type        = number
  default     = 8
}

variable "redshift_usage_limit_rpu_hours" {
  description = "Weekly compute limit in RPU-hours"
  type        = number
  default     = 40
}