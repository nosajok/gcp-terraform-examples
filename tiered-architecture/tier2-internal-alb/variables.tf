# Variables for Tier 2: Internal ALB + Cloud Run Services

variable "project_id" {
  description = "Google Cloud Project ID for this domain"
  type        = string
}

variable "region" {
  description = "Google Cloud region"
  type        = string
  default     = "us-central1"
}

variable "domain_name" {
  description = "Domain/team name (e.g., payments, orders, identity)"
  type        = string
  
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*[a-z0-9]$", var.domain_name))
    error_message = "Domain name must be lowercase letters, numbers, and hyphens only."
  }
}

# Network Configuration
variable "subnet_cidr" {
  description = "CIDR range for the domain subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "connector_cidr" {
  description = "CIDR range for VPC Access Connector"
  type        = string
  default     = "10.8.0.0/28"
}

variable "psc_nat_subnet_cidr" {
  description = "CIDR range for PSC NAT subnet"
  type        = string
  default     = "10.0.2.0/24"
}

# Services Configuration
variable "services" {
  description = "Map of Cloud Run services for this domain"
  type = map(object({
    image         = string
    cpu           = string
    memory        = string
    min_instances = number
    max_instances = number
    env_vars      = map(string)
  }))
  
  default = {
    api = {
      image         = "gcr.io/google-samples/hello-app:2.0"
      cpu           = "1"
      memory        = "512Mi"
      min_instances = 0
      max_instances = 10
      env_vars = {
        SERVICE_TYPE = "api"
      }
    }
    web = {
      image         = "gcr.io/google-samples/hello-app:1.0"
      cpu           = "0.5" 
      memory        = "256Mi"
      min_instances = 1
      max_instances = 5
      env_vars = {
        SERVICE_TYPE = "web"
      }
    }
  }
}

variable "default_service" {
  description = "Default service to route to when no specific path matches"
  type        = string
  default     = "web"
}

# Routing Configuration
variable "host_rules" {
  description = "Host-based routing rules"
  type = list(object({
    hosts        = list(string)
    path_matcher = string
  }))
  
  default = [
    {
      hosts        = ["*"]
      path_matcher = "default-matcher"
    }
  ]
}

variable "path_matchers" {
  description = "Path-based routing configuration"
  type = list(object({
    name            = string
    default_service = string
    path_rules = list(object({
      paths   = list(string)
      service = string
    }))
  }))
  
  default = [
    {
      name            = "default-matcher"
      default_service = "web"
      path_rules = [
        {
          paths   = ["/api/*"]
          service = "api"
        }
      ]
    }
  ]
}

# PSC Configuration
variable "allowed_gclb_projects" {
  description = "List of GCLB project IDs allowed to connect via PSC"
  type        = list(string)
  default     = []
}

# Labels
variable "labels" {
  description = "Labels to apply to resources"
  type        = map(string)
  default = {
    managed-by = "terraform"
    tier       = "tier2-internal-alb"
  }
}