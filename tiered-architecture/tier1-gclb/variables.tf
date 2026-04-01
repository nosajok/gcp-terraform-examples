# Variables for Tier 1: Global Load Balancer Federation

# Project Configuration
variable "project_id" {
  description = "Google Cloud Project ID for the load balancer"
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "Project ID must be 6-30 characters, start with lowercase letter, and contain only lowercase letters, numbers, and hyphens."
  }
}

variable "region" {
  description = "Primary region for the load balancer"
  type        = string
  default     = "us-central1"
  validation {
    condition = contains([
      "us-central1", "us-east1", "us-west1", "us-west2",
      "europe-west1", "europe-west2", "europe-west3", "europe-west4",
      "asia-southeast1", "asia-northeast1"
    ], var.region)
    error_message = "Region must be a valid Google Cloud region."
  }
}

variable "environment" {
  description = "Environment name (e.g., prod, staging, dev)"
  type        = string
  default     = "prod"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.environment))
    error_message = "Environment must start with a lowercase letter and contain only lowercase letters, numbers, and hyphens."
  }
}

# Domain and Routing Configuration
variable "primary_domain" {
  description = "Primary domain for the application (e.g., yourdomain.com)"
  type        = string
  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]?\\.[a-zA-Z]{2,}$", var.primary_domain))
    error_message = "Primary domain must be a valid domain name."
  }
}

variable "domain_configs" {
  description = "Configuration for each domain tier (maps to Tier 2 Internal ALBs)"
  type = list(object({
    domain                    = string       # Domain identifier (e.g., "payments", "orders")
    hostnames                = list(string)  # List of hostnames for this domain
    psc_service_attachment_uri = string      # PSC Service Attachment URI from Tier 2
    region                   = string        # Region of the Tier 2 deployment
    project_id              = string         # Project ID of the Tier 2 deployment
  }))
  
  validation {
    condition     = length(var.domain_configs) <= 50
    error_message = "Maximum 50 domain configurations supported (GCLB host rule limit)."
  }
  
  validation {
    condition = alltrue([
      for config in var.domain_configs :
      can(regex("^[a-z][a-z0-9-]*$", config.domain))
    ])
    error_message = "Domain identifiers must start with lowercase letter and contain only lowercase letters, numbers, and hyphens."
  }
}

variable "default_domain" {
  description = "Default domain to use for fallback routing (must match one of domain_configs)"
  type        = string
}

# SSL Configuration
variable "ssl_policy_name" {
  description = "Name of existing SSL policy to use (optional)"
  type        = string
  default     = null
}

# Security Configuration
variable "enable_cloud_armor" {
  description = "Enable Cloud Armor security policy"
  type        = bool
  default     = true
}

variable "rate_limit_threshold" {
  description = "Rate limit threshold (requests per minute). Set to 0 to disable."
  type        = number
  default     = 1000
  validation {
    condition     = var.rate_limit_threshold >= 0 && var.rate_limit_threshold <= 10000
    error_message = "Rate limit threshold must be between 0 and 10000 requests per minute."
  }
}

# CDN Configuration
variable "enable_cdn" {
  description = "Enable Cloud CDN for static content caching"
  type        = bool
  default     = true
}

# Health Check Configuration
variable "health_check_path" {
  description = "Path for health checks to PSC endpoints"
  type        = string
  default     = "/health"
  validation {
    condition     = can(regex("^/.*", var.health_check_path))
    error_message = "Health check path must start with '/'."
  }
}

# Monitoring and Alerting
variable "enable_logging" {
  description = "Enable HTTP(S) load balancer logging"
  type        = bool
  default     = true
}

variable "log_sampling_rate" {
  description = "Sampling rate for access logs (0.0 to 1.0)"
  type        = number
  default     = 1.0
  validation {
    condition     = var.log_sampling_rate >= 0.0 && var.log_sampling_rate <= 1.0
    error_message = "Log sampling rate must be between 0.0 and 1.0."
  }
}

# Resource Tagging
variable "labels" {
  description = "Labels to apply to all resources"
  type        = map(string)
  default = {
    managed-by    = "terraform"
    tier          = "tier1"
    component     = "gclb"
  }
  validation {
    condition = alltrue([
      for k, v in var.labels :
      can(regex("^[a-z][a-z0-9_-]*$", k)) && can(regex("^[a-z0-9_-]*$", v))
    ])
    error_message = "Label keys must start with lowercase letter. Keys and values can only contain lowercase letters, numbers, underscores, and hyphens."
  }
}