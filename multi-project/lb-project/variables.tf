# Variables for the load balancer project (External HTTPS LB + PSC Endpoint)

variable "lb_project_id" {
  description = "Google Cloud Project ID for the load balancer project"
  type        = string
}

variable "region" {
  description = "Google Cloud region"
  type        = string
  default     = "us-central1"
}

variable "service_name" {
  description = "Name of the service (used for resource naming)"
  type        = string
  default     = "my-app"
  
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*[a-z0-9]$", var.service_name))
    error_message = "Service name must start with a letter, contain only lowercase letters, numbers, and hyphens, and end with a letter or number."
  }
}

variable "domain_name" {
  description = "Domain name for the SSL certificate (e.g., myapp.example.com)"
  type        = string
  
  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])*(\\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])*)*\\.[a-zA-Z]{2,}$", var.domain_name))
    error_message = "Domain name must be a valid domain format (e.g., example.com, sub.example.com)."
  }
}

# Network Configuration
variable "psc_endpoint_subnet_cidr" {
  description = "CIDR block for PSC endpoint subnet"
  type        = string
  default     = "10.1.1.0/24"
}

# PSC Configuration
variable "psc_service_attachment_uri" {
  description = "URI of the PSC Service Attachment in the service project"
  type        = string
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

# Security Configuration
variable "enable_cloud_armor" {
  description = "Enable Cloud Armor security policy"
  type        = bool
  default     = false
}

variable "rate_limit_requests" {
  description = "Number of requests per interval for rate limiting"
  type        = number
  default     = 1000
}

variable "rate_limit_interval" {
  description = "Interval in seconds for rate limiting"
  type        = number
  default     = 60
}

variable "rate_limit_ban_duration" {
  description = "Duration in seconds to ban clients exceeding rate limit"
  type        = number
  default     = 300
}

variable "blocked_countries" {
  description = "List of country codes to block (e.g., ['CN', 'RU'])"
  type        = list(string)
  default     = []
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

# Labels and Tags
variable "labels" {
  description = "Labels to apply to resources"
  type        = map(string)
  default = {
    managed-by = "terraform"
    project    = "multi-project-lb"
  }
}