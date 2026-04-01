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

provider "google" {
  project = var.project_id
  region  = var.region
}

# Enable required APIs
resource "google_project_service" "cloud_run_api" {
  service = "run.googleapis.com"
  project = var.project_id
}

resource "google_project_service" "compute_api" {
  service = "compute.googleapis.com"
  project = var.project_id
}

# Cloud Run Service
resource "google_cloud_run_v2_service" "app" {
  name     = var.service_name
  location = var.region
  project  = var.project_id

  template {
    containers {
      image = var.container_image
      
      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = var.cpu_limit
          memory = var.memory_limit
        }
      }
    }

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }
  }

  traffic {
    percent = 100
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
  }

  depends_on = [google_project_service.cloud_run_api]
}

# Allow public access to Cloud Run service
resource "google_cloud_run_service_iam_policy" "public_access" {
  location = google_cloud_run_v2_service.app.location
  project  = google_cloud_run_v2_service.app.project
  service  = google_cloud_run_v2_service.app.name

  policy_data = data.google_iam_policy.public_access.policy_data
}

data "google_iam_policy" "public_access" {
  binding {
    role = "roles/run.invoker"
    members = [
      "allUsers",
    ]
  }
}

# Global IP Address for Load Balancer
resource "google_compute_global_address" "lb_ip" {
  name = "${var.service_name}-lb-ip"
}

# Managed SSL Certificate
resource "google_compute_managed_ssl_certificate" "ssl_cert" {
  name = "${var.service_name}-ssl-cert"

  managed {
    domains = [var.domain_name]
  }

  lifecycle {
    create_before_destroy = true
  }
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

# Backend Service
resource "google_compute_backend_service" "app_backend" {
  name                  = "${var.service_name}-backend"
  protocol              = "HTTP"
  port_name             = "http"
  timeout_sec           = 30
  enable_cdn            = var.enable_cdn
  
  backend {
    group = google_compute_region_network_endpoint_group.cloud_run_neg.id
  }

  # Health check for the backend
  health_checks = [google_compute_health_check.health_check.id]

  # CDN configuration
  dynamic "cdn_policy" {
    for_each = var.enable_cdn ? [1] : []
    content {
      cache_mode        = "CACHE_ALL_STATIC"
      default_ttl       = 300
      max_ttl          = 86400
      negative_caching  = true
    }
  }
}

# Health Check
resource "google_compute_health_check" "health_check" {
  name               = "${var.service_name}-health-check"
  check_interval_sec = 10
  timeout_sec        = 5

  http_health_check {
    port         = "8080"
    request_path = var.health_check_path
  }
}

# URL Map
resource "google_compute_url_map" "app_url_map" {
  name            = "${var.service_name}-url-map"
  default_service = google_compute_backend_service.app_backend.id

  # Optional: Add custom routing rules
  dynamic "host_rule" {
    for_each = var.custom_routing_rules
    content {
      hosts        = host_rule.value.hosts
      path_matcher = host_rule.value.path_matcher
    }
  }

  dynamic "path_matcher" {
    for_each = var.custom_routing_rules
    content {
      name            = path_matcher.value.path_matcher
      default_service = google_compute_backend_service.app_backend.id

      dynamic "path_rule" {
        for_each = path_matcher.value.path_rules
        content {
          paths   = path_rule.value.paths
          service = google_compute_backend_service.app_backend.id
        }
      }
    }
  }
}

# HTTPS Target Proxy
resource "google_compute_target_https_proxy" "https_proxy" {
  name             = "${var.service_name}-https-proxy"
  url_map          = google_compute_url_map.app_url_map.id
  ssl_certificates = [google_compute_managed_ssl_certificate.ssl_cert.id]

  # Security policy (optional)
  dynamic "ssl_policy" {
    for_each = var.ssl_policy != "" ? [var.ssl_policy] : []
    content {
      ssl_policy = ssl_policy.value
    }
  }
}

# HTTP Target Proxy (for redirects)
resource "google_compute_target_http_proxy" "http_proxy" {
  name    = "${var.service_name}-http-proxy"
  url_map = google_compute_url_map.redirect_https.id
}

# URL Map for HTTP to HTTPS redirect
resource "google_compute_url_map" "redirect_https" {
  name = "${var.service_name}-redirect-https"

  default_url_redirect {
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
    https_redirect         = true
  }
}

# HTTPS Global Forwarding Rule
resource "google_compute_global_forwarding_rule" "https_rule" {
  name       = "${var.service_name}-https-rule"
  port_range = "443"
  target     = google_compute_target_https_proxy.https_proxy.id
  ip_address = google_compute_global_address.lb_ip.address
}

# HTTP Global Forwarding Rule (for redirects)
resource "google_compute_global_forwarding_rule" "http_rule" {
  name       = "${var.service_name}-http-rule"
  port_range = "80"
  target     = google_compute_target_http_proxy.http_proxy.id
  ip_address = google_compute_global_address.lb_ip.address
}