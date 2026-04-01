# Tier 2: Internal ALB + Cloud Run Services for a Domain/Team
# This represents one domain (e.g., payments, orders, identity)
# Each domain can have 20-50 Cloud Run services behind one Internal ALB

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
  project = var.project_id
  region  = var.region
}

# Random suffix for unique naming
resource "random_id" "suffix" {
  byte_length = 4
}

# Enable required APIs
resource "google_project_service" "required_apis" {
  for_each = toset([
    "run.googleapis.com",
    "compute.googleapis.com",
    "vpcaccess.googleapis.com"
  ])
  
  service = each.value
  project = var.project_id
  disable_dependent_services = false
}

# Wait for APIs to be enabled
resource "time_sleep" "wait_for_apis" {
  depends_on = [google_project_service.required_apis]
  create_duration = "30s"
}

# VPC Network for the domain
resource "google_compute_network" "domain_vpc" {
  name                    = "${var.domain_name}-vpc-${random_id.suffix.hex}"
  auto_create_subnetworks = false
  
  depends_on = [time_sleep.wait_for_apis]
}

# Subnet for Cloud Run and Internal ALB
resource "google_compute_subnetwork" "domain_subnet" {
  name          = "${var.domain_name}-subnet"
  network       = google_compute_network.domain_vpc.name
  ip_cidr_range = var.subnet_cidr
  region        = var.region
  
  private_ip_google_access = true
}

# VPC Connector for Cloud Run
resource "google_vpc_access_connector" "domain_connector" {
  name          = "${var.domain_name}-connector"
  region        = var.region
  ip_cidr_range = var.connector_cidr
  network       = google_compute_network.domain_vpc.name
}

# Service Account for Cloud Run services
resource "google_service_account" "domain_services_sa" {
  account_id   = "${var.domain_name}-services-sa"
  display_name = "Service Account for ${var.domain_name} domain services"
}

# Cloud Run Services for this domain
resource "google_cloud_run_v2_service" "domain_services" {
  for_each = var.services
  
  name     = "${var.domain_name}-${each.key}-${random_id.suffix.hex}"
  location = var.region

  template {
    containers {
      image = each.value.image
      
      # Service-specific environment variables
      dynamic "env" {
        for_each = each.value.env_vars
        content {
          name  = env.key
          value = env.value
        }
      }
      
      # Common domain environment variables
      env {
        name  = "DOMAIN"
        value = var.domain_name
      }
      
      env {
        name  = "SERVICE_NAME"
        value = each.key
      }

      resources {
        limits = {
          cpu    = each.value.cpu
          memory = each.value.memory
        }
      }

      ports {
        container_port = 8080
      }
    }

    scaling {
      min_instance_count = each.value.min_instances
      max_instance_count = each.value.max_instances
    }

    vpc_access {
      connector = google_vpc_access_connector.domain_connector.id
      egress    = "PRIVATE_RANGES_ONLY"
    }

    service_account = google_service_account.domain_services_sa.email
  }

  traffic {
    percent = 100
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
  }
}

# Internal Health Check
resource "google_compute_region_health_check" "internal_health_check" {
  name   = "${var.domain_name}-health-check"
  region = var.region

  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port         = "8080"
    request_path = "/health"
  }
}

# Network Endpoint Groups - One per Cloud Run service
resource "google_compute_region_network_endpoint_group" "service_negs" {
  for_each = var.services
  
  name                  = "${var.domain_name}-${each.key}-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region
  
  cloud_run {
    service = google_cloud_run_v2_service.domain_services[each.key].name
  }
}

# Internal Backend Services - One per Cloud Run service
resource "google_compute_region_backend_service" "service_backends" {
  for_each = var.services
  
  name                  = "${var.domain_name}-${each.key}-backend"
  region                = var.region
  protocol              = "HTTP"
  timeout_sec           = 30
  load_balancing_scheme = "INTERNAL_MANAGED"

  backend {
    group = google_compute_region_network_endpoint_group.service_negs[each.key].id
  }

  health_checks = [google_compute_region_health_check.internal_health_check.id]
}

# Internal URL Map with path-based routing
resource "google_compute_region_url_map" "internal_url_map" {
  name            = "${var.domain_name}-internal-url-map"
  region          = var.region
  default_service = google_compute_region_backend_service.service_backends[var.default_service].id

  # Dynamic path rules for each service
  dynamic "path_matcher" {
    for_each = var.path_matchers
    content {
      name            = path_matcher.value.name
      default_service = google_compute_region_backend_service.service_backends[path_matcher.value.default_service].id

      dynamic "path_rule" {
        for_each = path_matcher.value.path_rules
        content {
          paths   = path_rule.value.paths
          service = google_compute_region_backend_service.service_backends[path_rule.value.service].id
        }
      }
    }
  }

  dynamic "host_rule" {
    for_each = var.host_rules
    content {
      hosts        = host_rule.value.hosts
      path_matcher = host_rule.value.path_matcher
    }
  }
}

# Internal Target HTTP Proxy
resource "google_compute_region_target_http_proxy" "internal_proxy" {
  name    = "${var.domain_name}-internal-proxy"
  region  = var.region
  url_map = google_compute_region_url_map.internal_url_map.id
}

# Internal IP for the ALB
resource "google_compute_address" "internal_lb_ip" {
  name         = "${var.domain_name}-internal-lb-ip"
  region       = var.region
  subnetwork   = google_compute_subnetwork.domain_subnet.id
  address_type = "INTERNAL"
}

# Internal Forwarding Rule (Internal ALB)
resource "google_compute_forwarding_rule" "internal_alb" {
  name                  = "${var.domain_name}-internal-alb"
  region                = var.region
  ip_protocol           = "TCP"
  port_range            = "80"
  target                = google_compute_region_target_http_proxy.internal_proxy.id
  ip_address            = google_compute_address.internal_lb_ip.id
  load_balancing_scheme = "INTERNAL_MANAGED"
  subnetwork            = google_compute_subnetwork.domain_subnet.id
  network               = google_compute_network.domain_vpc.id
}

# PSC Service Attachment to expose this domain to Tier 1 GLCBs
resource "google_compute_service_attachment" "domain_psc_attachment" {
  name        = "${var.domain_name}-psc-attachment"
  region      = var.region
  description = "PSC Service Attachment for ${var.domain_name} domain"

  target_service = google_compute_forwarding_rule.internal_alb.id

  connection_preference = "ACCEPT_AUTOMATIC"

  # Allow specific GCLB projects to connect
  dynamic "consumer_accept_lists" {
    for_each = var.allowed_gclb_projects
    content {
      project_id_or_num = consumer_accept_lists.value
      connection_limit  = 5
    }
  }

  nat_subnets = [google_compute_subnetwork.psc_nat_subnet.id]
  
  enable_proxy_protocol = false
}

# NAT subnet for PSC
resource "google_compute_subnetwork" "psc_nat_subnet" {
  name          = "${var.domain_name}-psc-nat-subnet"
  network       = google_compute_network.domain_vpc.name
  ip_cidr_range = var.psc_nat_subnet_cidr
  region        = var.region
  purpose       = "PRIVATE_SERVICE_CONNECT"
}