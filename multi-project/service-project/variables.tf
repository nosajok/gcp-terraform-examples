# Variables for the service project (Cloud Run + Database + PSC Service Attachment)

variable "service_project_id" {
  description = "Google Cloud Project ID for the service project"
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

# Network Configuration
variable "service_subnet_cidr" {
  description = "CIDR block for the service subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "proxy_subnet_cidr" {
  description = "CIDR block for the proxy-only subnet (required for Internal ALB)"
  type        = string
  default     = "10.0.3.0/24"
}

variable "psc_nat_subnet_cidr" {
  description = "CIDR block for PSC NAT subnet"
  type        = string
  default     = "10.0.2.0/24"
}

variable "connector_cidr_range" {
  description = "CIDR range for VPC Access Connector"
  type        = string
  default     = "10.8.0.0/28"
}

# Database Configuration
variable "database_name" {
  description = "Name of the application database"
  type        = string
  default     = "appdb"
}

variable "db_user" {
  description = "Database user name"
  type        = string
  default     = "appuser"
}

variable "db_password" {
  description = "Database password (should be passed via environment variable)"
  type        = string
  sensitive   = true
  
  validation {
    condition     = length(var.db_password) >= 8
    error_message = "Database password must be at least 8 characters long."
  }
}

variable "db_tier" {
  description = "Database instance tier"
  type        = string
  default     = "db-f1-micro"
}

variable "enable_deletion_protection" {
  description = "Enable deletion protection on the database instance"
  type        = bool
  default     = false
}

# Cloud Run Configuration
variable "container_image" {
  description = "Container image for the Cloud Run service"
  type        = string
  default     = "gcr.io/google-samples/hello-app:2.0"
}

variable "cloud_run_cpu" {
  description = "CPU allocation for Cloud Run service"
  type        = string
  default     = "1"
}

variable "cloud_run_memory" {
  description = "Memory allocation for Cloud Run service"
  type        = string
  default     = "512Mi"
}

variable "min_instance_count" {
  description = "Minimum number of Cloud Run instances"
  type        = number
  default     = 0
}

variable "max_instance_count" {
  description = "Maximum number of Cloud Run instances"
  type        = number
  default     = 10
}

# Health Check Configuration
variable "health_check_path" {
  description = "Path for health check requests (not used with serverless NEGs like Cloud Run)"
  type        = string
  default     = "/"
}

# PSC Configuration
variable "allowed_consumer_projects" {
  description = "List of projects allowed to connect via PSC"
  type = list(object({
    project_id       = string
    connection_limit = number
  }))
  default = []
}

# Labels
variable "labels" {
  description = "Labels to apply to resources"
  type        = map(string)
  default = {
    managed-by = "terraform"
    project    = "multi-project-service"
  }
}