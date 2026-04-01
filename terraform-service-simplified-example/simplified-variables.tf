# Variables for simplified HTTPS Load Balancer → Cloud Run setup

variable "project_id" {
  description = "Google Cloud Project ID"
  type        = string
}

variable "region" {
  description = "Google Cloud region for Cloud Run service"
  type        = string
  default     = "us-central1"
}

variable "service_name" {
  description = "Name of the service (used for resource naming)"
  type        = string
  
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*[a-z0-9]$", var.service_name))
    error_message = "Service name must start with a letter, contain only lowercase letters, numbers, and hyphens, and end with a letter or number."
  }
}

variable "domain_name" {
  description = "Domain name for the SSL certificate (e.g., myapp.example.com)"
  type        = string
  
  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]*\\.[a-zA-Z]{2,}$", var.domain_name))
    error_message = "Domain name must be a valid domain format."
  }
}

# Cloud Run Configuration
variable "container_image" {
  description = "Container image for the Cloud Run service"
  type        = string
  default     = "gcr.io/google-samples/hello-app:2.0"
}

variable "cpu_limit" {
  description = "CPU limit for Cloud Run containers"
  type        = string
  default     = "1"
  
  validation {
    condition     = contains(["0.08", "0.17", "0.25", "0.33", "0.5", "0.75", "1", "2", "4", "6", "8"], var.cpu_limit)
    error_message = "CPU limit must be one of: 0.08, 0.17, 0.25, 0.33, 0.5, 0.75, 1, 2, 4, 6, 8."
  }
}

variable "memory_limit" {
  description = "Memory limit for Cloud Run containers"
  type        = string
  default     = "512Mi"
  
  validation {
    condition = can(regex("^[0-9]+(Mi|Gi)$", var.memory_limit))
    error_message = "Memory limit must be in format like '512Mi' or '2Gi'."
  }
}

variable "min_instances" {
  description = "Minimum number of Cloud Run instances"
  type        = number
  default     = 0
  
  validation {
    condition     = var.min_instances >= 0 && var.min_instances <= 1000
    error_message = "Minimum instances must be between 0 and 1000."
  }
}

variable "max_instances" {
  description = "Maximum number of Cloud Run instances"
  type        = number
  default     = 100
  
  validation {
    condition     = var.max_instances >= 1 && var.max_instances <= 1000
    error_message = "Maximum instances must be between 1 and 1000."
  }
}

# Load Balancer Configuration
variable "enable_cdn" {
  description = "Enable Cloud CDN for the backend service"
  type        = bool
  default     = true
}

variable "health_check_path" {
  description = "Path for health check requests"
  type        = string
  default     = "/"
}

variable "ssl_policy" {
  description = "SSL policy name for the HTTPS proxy (optional)"
  type        = string
  default     = ""
}

# Advanced Routing Configuration
variable "custom_routing_rules" {
  description = "Custom routing rules for the load balancer"
  type = list(object({
    hosts        = list(string)
    path_matcher = string
    path_rules = list(object({
      paths = list(string)
    }))
  }))
  default = []
}

# Environment Variables for Cloud Run
variable "environment_variables" {
  description = "Environment variables for the Cloud Run service"
  type        = map(string)
  default     = {}
}

variable "service_annotations" {
  description = "Annotations for the Cloud Run service"
  type        = map(string)
  default = {
    "run.googleapis.com/ingress" = "all"
  }
}