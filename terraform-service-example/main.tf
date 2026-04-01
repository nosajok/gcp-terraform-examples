# Simplified Terraform: HTTPS Load Balancer → Cloud Run

terraform {
  required_version = ">= 1.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

# Configure the Google Cloud Provider
provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

# Random suffix for unique resource naming
resource "random_id" "suffix" {
  byte_length = 4
}

# VPC Network
resource "google_compute_network" "main" {
  name                    = "${var.service_name}-vpc-${random_id.suffix.hex}"
  auto_create_subnetworks = false

  depends_on = [google_project_service.compute_api]
}

# Subnet for the application
resource "google_compute_subnetwork" "app_subnet" {
  name          = "${var.service_name}-app-subnet"
  network       = google_compute_network.main.name
  ip_cidr_range = var.app_subnet_cidr
  region        = var.region

  # Enable private Google access for instances without external IPs
  private_ip_google_access = true
}

# Firewall rule for HTTP traffic
resource "google_compute_firewall" "allow_http" {
  name    = "${var.service_name}-allow-http"
  network = google_compute_network.main.name

  allow {
    protocol = "tcp"
    ports    = ["80", "443", "8080"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["web-server"]
}

# Firewall rule for internal communication
resource "google_compute_firewall" "allow_internal" {
  name    = "${var.service_name}-allow-internal"
  network = google_compute_network.main.name

  allow {
    protocol = "tcp"
    ports    = ["0-65535"]
  }

  allow {
    protocol = "udp"
    ports    = ["0-65535"]
  }

  allow {
    protocol = "icmp"
  }

  source_ranges = [var.app_subnet_cidr]
}

# Cloud SQL Database Instance
resource "google_sql_database_instance" "main" {
  name             = "${var.service_name}-db-${random_id.suffix.hex}"
  database_version = "POSTGRES_15"
  project          = var.project_id
  region           = var.region
  
  deletion_protection = var.enable_deletion_protection

  settings {
    tier = var.db_tier

    backup_configuration {
      enabled    = true
      start_time = "03:00"
    }

    ip_configuration {
      ipv4_enabled                                  = false
      private_network                              = google_compute_network.main.id
      enable_private_path_for_google_cloud_services = true
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }

    database_flags {
      name  = "log_connections"
      value = "on"
    }

    maintenance_window {
      day  = 7
      hour = 3
    }
  }

  depends_on = [google_service_networking_connection.private_vpc_connection]
}

# Database
resource "google_sql_database" "app_db" {
  name     = var.database_name
  instance = google_sql_database_instance.main.name
}

# Database user
resource "google_sql_user" "app_user" {
  name     = var.db_user
  instance = google_sql_database_instance.main.name
  password = var.db_password
}

# Reserve IP range for private services access
resource "google_compute_global_address" "private_ip_address" {
  name          = "${var.service_name}-private-ip"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.main.id

  depends_on = [google_project_service.compute_api]
}

# Private connection between VPC and services
resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = google_compute_network.main.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_address.name]
}

# Cloud Run Service
resource "google_cloud_run_v2_service" "app_service" {
  name     = "${var.service_name}-${random_id.suffix.hex}"
  location = var.region
  project  = var.project_id

  template {
    containers {
      image = var.container_image

      # Environment variables
      env {
        name  = "DB_HOST"
        value = google_sql_database_instance.main.private_ip_address
      }
      
      env {
        name  = "DB_NAME"
        value = google_sql_database.app_db.name
      }
      
      env {
        name  = "DB_USER"
        value = google_sql_user.app_user.name
      }
      
      env {
        name = "DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = "latest"
          }
        }
      }

      resources {
        limits = {
          cpu    = var.cloud_run_cpu
          memory = var.cloud_run_memory
        }
      }

      ports {
        container_port = 8080
      }
    }

    scaling {
      min_instance_count = var.min_instance_count
      max_instance_count = var.max_instance_count
    }

    vpc_access {
      connector = google_vpc_access_connector.connector.id
      egress    = "PRIVATE_RANGES_ONLY"
    }

    service_account = google_service_account.app_service_account.email
  }

  traffic {
    percent = 100
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
  }

  depends_on = [google_project_service.cloud_run_api]
}

# VPC Connector for Cloud Run to access VPC resources
resource "google_vpc_access_connector" "connector" {
  name          = "${var.service_name}-connector"
  region        = var.region
  ip_cidr_range = var.connector_cidr_range
  network       = google_compute_network.main.name

  depends_on = [google_project_service.vpcaccess_api]
}

# Service Account for the application
resource "google_service_account" "app_service_account" {
  account_id   = "${var.service_name}-app-sa"
  display_name = "${var.service_name} Service Account"
  project      = var.project_id
}

# Grant Cloud SQL client role to the service account
resource "google_project_iam_member" "sql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.app_service_account.email}"
}

# Grant secret accessor role for database password
resource "google_secret_manager_secret_iam_member" "db_password_access" {
  secret_id = google_secret_manager_secret.db_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.app_service_account.email}"
}

# Secret Manager for sensitive data
resource "google_secret_manager_secret" "db_password" {
  secret_id = "${var.service_name}-db-password-${random_id.suffix.hex}"
  
  replication {
    auto {}
  }

  depends_on = [google_project_service.secret_manager_api]
}

# Store the database password in Secret Manager
resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = var.db_password
}

# Load Balancer components
resource "google_compute_global_address" "lb_ip" {
  name = "${var.service_name}-lb-ip"

  depends_on = [google_project_service.compute_api]
}

resource "google_compute_managed_ssl_certificate" "ssl_cert" {
  count = var.domain_name != "" ? 1 : 0
  
  name = "${var.service_name}-ssl-cert"

  managed {
    domains = [var.domain_name]
  }
}

# Backend service for Cloud Run
resource "google_compute_region_network_endpoint_group" "cloud_run_neg" {
  name                  = "${var.service_name}-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region
  
  cloud_run {
    service = google_cloud_run_v2_service.app_service.name
  }
}

resource "google_compute_backend_service" "app_backend" {
  name                  = "${var.service_name}-backend"
  protocol              = "HTTP"
  port_name             = "http"
  timeout_sec           = 30
  
  backend {
    group = google_compute_region_network_endpoint_group.cloud_run_neg.id
  }
}

# HTTP(S) Load Balancer
resource "google_compute_url_map" "app_url_map" {
  name            = "${var.service_name}-url-map"
  default_service = google_compute_backend_service.app_backend.id
}

resource "google_compute_target_https_proxy" "app_https_proxy" {
  count   = var.domain_name != "" ? 1 : 0
  name    = "${var.service_name}-https-proxy"
  url_map = google_compute_url_map.app_url_map.id
  ssl_certificates = [google_compute_managed_ssl_certificate.ssl_cert[0].id]
}

resource "google_compute_target_http_proxy" "app_http_proxy" {
  name    = "${var.service_name}-http-proxy"
  url_map = google_compute_url_map.app_url_map.id
}

resource "google_compute_global_forwarding_rule" "http_rule" {
  name       = "${var.service_name}-http-rule"
  port_range = "80"
  target     = google_compute_target_http_proxy.app_http_proxy.id
  ip_address = google_compute_global_address.lb_ip.address
}

resource "google_compute_global_forwarding_rule" "https_rule" {
  count      = var.domain_name != "" ? 1 : 0
  name       = "${var.service_name}-https-rule"
  port_range = "443"
  target     = google_compute_target_https_proxy.app_https_proxy[0].id
  ip_address = google_compute_global_address.lb_ip.address
}

# Enable required APIs
resource "google_project_service" "cloud_run_api" {
  service = "run.googleapis.com"
  project = var.project_id

  disable_dependent_services = false
}

resource "google_project_service" "sql_api" {
  service = "sql-component.googleapis.com"
  project = var.project_id

  disable_dependent_services = false
}

resource "google_project_service" "compute_api" {
  service = "compute.googleapis.com"
  project = var.project_id

  disable_dependent_services = false
}

resource "google_project_service" "vpcaccess_api" {
  service = "vpcaccess.googleapis.com"
  project = var.project_id

  disable_dependent_services = false
}

resource "google_project_service" "secret_manager_api" {
  service = "secretmanager.googleapis.com"
  project = var.project_id

  disable_dependent_services = false
}

resource "google_project_service" "service_networking_api" {
  service = "servicenetworking.googleapis.com"
  project = var.project_id

  disable_dependent_services = false
}