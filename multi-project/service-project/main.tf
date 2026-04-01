# Service Project: Cloud Run + Database + PSC Service Attachment
# This project hosts the actual application services

terraform {
  required_version = ">= 1.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.9"
    }
  }
}

provider "google" {
  project = var.service_project_id
  region  = var.region
}

# Random suffix for unique resource naming
resource "random_id" "suffix" {
  byte_length = 4
}

# Enable required APIs
resource "google_project_service" "required_apis" {
  for_each = toset([
    "run.googleapis.com",
    "sql-component.googleapis.com",
    "compute.googleapis.com",
    "vpcaccess.googleapis.com",
    "secretmanager.googleapis.com",
    "servicenetworking.googleapis.com"
  ])
  
  service = each.value
  project = var.service_project_id
  disable_dependent_services = false
}

# Wait for APIs to be fully enabled
resource "time_sleep" "wait_for_apis" {
  depends_on = [google_project_service.required_apis]
  create_duration = "60s"
}

# VPC Network for the service
resource "google_compute_network" "service_vpc" {
  name                    = "${var.service_name}-service-vpc-${random_id.suffix.hex}"
  auto_create_subnetworks = false
  
  depends_on = [time_sleep.wait_for_apis]
}

# Subnet for Cloud Run and database
resource "google_compute_subnetwork" "service_subnet" {
  name          = "${var.service_name}-service-subnet"
  network       = google_compute_network.service_vpc.name
  ip_cidr_range = var.service_subnet_cidr
  region        = var.region
  
  private_ip_google_access = true
}

# Private IP range for Cloud SQL
resource "google_compute_global_address" "private_ip_range" {
  name          = "${var.service_name}-private-ip"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.service_vpc.id
  
  depends_on = [time_sleep.wait_for_apis]
}

# Private VPC connection for Cloud SQL
resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = google_compute_network.service_vpc.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_range.name]
}

# Cloud SQL Database Instance
resource "google_sql_database_instance" "main" {
  name             = "${var.service_name}-db-${random_id.suffix.hex}"
  database_version = "POSTGRES_15"
  region           = var.region
  deletion_protection = var.enable_deletion_protection

  settings {
    tier = var.db_tier

    backup_configuration {
      enabled    = true
      start_time = "03:00"
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.service_vpc.id
      enable_private_path_for_google_cloud_services = true
    }

    database_flags {
      name  = "log_checkpoints"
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

# Service Account for Cloud Run
resource "google_service_account" "cloud_run_sa" {
  account_id   = "${var.service_name}-run-sa"
  display_name = "Cloud Run Service Account for ${var.service_name}"
}

# IAM permissions for service account
resource "google_project_iam_member" "sql_client" {
  project = var.service_project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

# Secret Manager for database password
resource "google_secret_manager_secret" "db_password" {
  secret_id = "${var.service_name}-db-password-${random_id.suffix.hex}"
  
  replication {
    auto {}
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = var.db_password
}

# Grant secret access to service account
resource "google_secret_manager_secret_iam_member" "db_password_access" {
  secret_id = google_secret_manager_secret.db_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

# VPC Connector for Cloud Run to access VPC resources
resource "google_vpc_access_connector" "connector" {
  name          = "${var.service_name}-connector"
  region        = var.region
  ip_cidr_range = var.connector_cidr_range
  network       = google_compute_network.service_vpc.name
}

# Cloud Run Service
resource "google_cloud_run_v2_service" "app" {
  name     = "${var.service_name}-${random_id.suffix.hex}"
  location = var.region

  template {
    containers {
      image = var.container_image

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

    service_account = google_service_account.cloud_run_sa.email
  }

  traffic {
    percent = 100
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
  }
}

# Internal Load Balancer for PSC
resource "google_compute_region_health_check" "health_check" {
  name   = "${var.service_name}-health-check"
  region = var.region

  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port         = "8080"
    request_path = var.health_check_path
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# Network Endpoint Group for Cloud Run
resource "google_compute_region_network_endpoint_group" "cloud_run_neg" {
  name                  = "${var.service_name}-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region
  
  cloud_run {
    service = google_cloud_run_v2_service.app.name
  }
}

# Internal Backend Service
resource "google_compute_region_backend_service" "internal_backend" {
  name                  = "${var.service_name}-internal-backend"
  region                = var.region
  protocol              = "HTTP"
  timeout_sec           = 30
  load_balancing_scheme = "INTERNAL_MANAGED"

  backend {
    group = google_compute_region_network_endpoint_group.cloud_run_neg.id
  }

  health_checks = [google_compute_region_health_check.health_check.id]
}

# Internal URL Map
resource "google_compute_region_url_map" "internal_url_map" {
  name            = "${var.service_name}-internal-url-map"
  region          = var.region
  default_service = google_compute_region_backend_service.internal_backend.id
}

# Internal Target HTTP Proxy
resource "google_compute_region_target_http_proxy" "internal_proxy" {
  name    = "${var.service_name}-internal-proxy"
  region  = var.region
  url_map = google_compute_region_url_map.internal_url_map.id
}

# Reserve internal IP for the internal load balancer
resource "google_compute_address" "internal_lb_ip" {
  name         = "${var.service_name}-internal-lb-ip"
  region       = var.region
  subnetwork   = google_compute_subnetwork.service_subnet.id
  address_type = "INTERNAL"
}

# Internal Forwarding Rule
resource "google_compute_forwarding_rule" "internal_lb" {
  name                  = "${var.service_name}-internal-lb"
  region                = var.region
  ip_protocol           = "TCP"
  port_range            = "80"
  target                = google_compute_region_target_http_proxy.internal_proxy.id
  ip_address            = google_compute_address.internal_lb_ip.id
  load_balancing_scheme = "INTERNAL_MANAGED"
  subnetwork            = google_compute_subnetwork.service_subnet.id
  network               = google_compute_network.service_vpc.id
}

# PSC Service Attachment to expose the service to other projects
resource "google_compute_service_attachment" "psc_service_attachment" {
  name        = "${var.service_name}-psc-attachment"
  region      = var.region
  description = "PSC Service Attachment for ${var.service_name}"

  # Reference to the internal load balancer
  target_service = google_compute_forwarding_rule.internal_lb.id

  # Connection preference - ACCEPT_AUTOMATIC allows any project to connect
  # Use ACCEPT_MANUAL for more control
  connection_preference = "ACCEPT_AUTOMATIC"

  # Optionally specify which projects can connect
  dynamic "consumer_accept_lists" {
    for_each = var.allowed_consumer_projects
    content {
      project_id_or_num = consumer_accept_lists.value.project_id
      connection_limit  = consumer_accept_lists.value.connection_limit
    }
  }

  # NAT subnets - Required for PSC
  nat_subnets = [google_compute_subnetwork.psc_nat_subnet.id]

  enable_proxy_protocol = false
}

# NAT subnet for PSC Service Attachment
resource "google_compute_subnetwork" "psc_nat_subnet" {
  name          = "${var.service_name}-psc-nat-subnet"
  network       = google_compute_network.service_vpc.name
  ip_cidr_range = var.psc_nat_subnet_cidr
  region        = var.region
  purpose       = "PRIVATE_SERVICE_CONNECT"
}