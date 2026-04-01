# Load Balancer Project: External HTTPS Load Balancer + PSC Endpoint
# This project hosts the external-facing load balancer and connects via PSC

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
  project = var.lb_project_id
  region  = var.region
}

# Random suffix for unique resource naming
resource "random_id" "suffix" {
  byte_length = 4
}

# Enable required APIs
resource "google_project_service" "required_apis" {
  for_each = toset([
    "compute.googleapis.com",
    "certificatemanager.googleapis.com"
  ])
  
  service = each.value
  project = var.lb_project_id
  disable_dependent_services = false
}

# Wait for APIs to be fully enabled
resource "time_sleep" "wait_for_apis" {
  depends_on = [google_project_service.required_apis]
  create_duration = "60s"
}

# VPC Network for the load balancer project
resource "google_compute_network" "lb_vpc" {
  name                    = "${var.service_name}-lb-vpc-${random_id.suffix.hex}"
  auto_create_subnetworks = false
  
  depends_on = [time_sleep.wait_for_apis]
}

# Subnet for PSC endpoints
resource "google_compute_subnetwork" "psc_endpoint_subnet" {
  name          = "${var.service_name}-psc-endpoint-subnet"
  network       = google_compute_network.lb_vpc.name
  ip_cidr_range = var.psc_endpoint_subnet_cidr
  region        = var.region
  
  private_ip_google_access = true
  
  depends_on = [time_sleep.wait_for_apis]
}

# Reserve IP address for PSC endpoint
resource "google_compute_address" "psc_endpoint_ip" {
  name         = "${var.service_name}-psc-endpoint-ip"
  region       = var.region
  subnetwork   = google_compute_subnetwork.psc_endpoint_subnet.id
  address_type = "INTERNAL"
}

# PSC Endpoint to connect to the service in the other project
resource "google_compute_forwarding_rule" "psc_endpoint" {
  name                  = "${var.service_name}-psc-endpoint"
  region                = var.region
  load_balancing_scheme = ""  # Empty for PSC endpoints
  target                = var.psc_service_attachment_uri
  network               = google_compute_network.lb_vpc.id
  ip_address            = google_compute_address.psc_endpoint_ip.id
}

# Global IP address for the external load balancer
resource "google_compute_global_address" "external_lb_ip" {
  name = "${var.service_name}-external-lb-ip"
  
  depends_on = [time_sleep.wait_for_apis]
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
  
  depends_on = [time_sleep.wait_for_apis]
}

# Health Check for the PSC endpoint
resource "google_compute_health_check" "psc_health_check" {
  name               = "${var.service_name}-psc-health-check"
  check_interval_sec = 10
  timeout_sec        = 5

  http_health_check {
    port         = "80"
    request_path = var.health_check_path
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# Backend Service that points to the PSC endpoint
resource "google_compute_backend_service" "psc_backend" {
  name                  = "${var.service_name}-psc-backend"
  protocol              = "HTTP"
  port_name             = "http"
  timeout_sec           = 30
  enable_cdn            = var.enable_cdn
  
  backend {
    group = google_compute_region_network_endpoint_group.psc_neg.id
  }

  health_checks = [google_compute_health_check.psc_health_check.id]

  # CDN configuration if enabled
  dynamic "cdn_policy" {
    for_each = var.enable_cdn ? [1] : []
    content {
      cache_mode        = "CACHE_ALL_STATIC"
      default_ttl       = 300
      max_ttl          = 86400
      negative_caching  = true

      cache_key_policy {
        include_host         = true
        include_protocol     = true
        include_query_string = false
      }
    }
  }
}

# Network Endpoint Group for the PSC endpoint
resource "google_compute_region_network_endpoint_group" "psc_neg" {
  name                  = "${var.service_name}-psc-neg"
  network_endpoint_type = "PRIVATE_SERVICE_CONNECT"
  region                = var.region
  
  psc_target_service = var.psc_service_attachment_uri
  network            = google_compute_network.lb_vpc.id
  subnetwork         = google_compute_subnetwork.psc_endpoint_subnet.id
}

# Global URL Map
resource "google_compute_url_map" "external_url_map" {
  name            = "${var.service_name}-external-url-map"
  default_service = google_compute_backend_service.psc_backend.id

  # Optional: Add custom host and path rules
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
      default_service = google_compute_backend_service.psc_backend.id

      dynamic "path_rule" {
        for_each = path_matcher.value.path_rules
        content {
          paths   = path_rule.value.paths
          service = google_compute_backend_service.psc_backend.id
        }
      }
    }
  }
}

# HTTPS Target Proxy
resource "google_compute_target_https_proxy" "https_proxy" {
  name             = "${var.service_name}-https-proxy"
  url_map          = google_compute_url_map.external_url_map.id
  ssl_certificates = [google_compute_managed_ssl_certificate.ssl_cert.id]

  # Optional SSL policy
  ssl_policy = var.ssl_policy != "" ? var.ssl_policy : null
}

# HTTPS Global Forwarding Rule
resource "google_compute_global_forwarding_rule" "https_rule" {
  name       = "${var.service_name}-https-rule"
  port_range = "443"
  target     = google_compute_target_https_proxy.https_proxy.id
  ip_address = google_compute_global_address.external_lb_ip.address
}

# HTTP to HTTPS Redirect
resource "google_compute_url_map" "redirect_https" {
  name = "${var.service_name}-redirect-https"

  default_url_redirect {
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
    https_redirect         = true
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# HTTP Target Proxy (for redirects)
resource "google_compute_target_http_proxy" "http_proxy" {
  name    = "${var.service_name}-http-proxy"
  url_map = google_compute_url_map.redirect_https.id
}

# HTTP Global Forwarding Rule (for redirects)
resource "google_compute_global_forwarding_rule" "http_rule" {
  name       = "${var.service_name}-http-rule"
  port_range = "80"
  target     = google_compute_target_http_proxy.http_proxy.id
  ip_address = google_compute_global_address.external_lb_ip.address
}

# Optional: Cloud Armor Security Policy
resource "google_compute_security_policy" "security_policy" {
  count = var.enable_cloud_armor ? 1 : 0
  name  = "${var.service_name}-security-policy"

  # Default rule - allow all traffic unless explicitly denied
  rule {
    action   = "allow"
    priority = "2147483647"
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    description = "Default rule"
  }

  # Rate limiting rule
  rule {
    action   = "rate_based_ban"
    priority = "1000"
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    description = "Rate limiting rule"
    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
      rate_limit_threshold {
        count        = var.rate_limit_requests
        interval_sec = var.rate_limit_interval
      }
      ban_duration_sec = var.rate_limit_ban_duration
    }
  }

  # Geo-blocking rule (example)
  dynamic "rule" {
    for_each = length(var.blocked_countries) > 0 ? [1] : []
    content {
      action   = "deny(403)"
      priority = "1001"
      match {
        expr {
          expression = "origin.region_code in [${join(",", formatlist("'%s'", var.blocked_countries))}]"
        }
      }
      description = "Block traffic from specified countries"
    }
  }
}

# Apply Cloud Armor policy to backend service
resource "google_compute_backend_service" "psc_backend_with_armor" {
  count = var.enable_cloud_armor ? 1 : 0
  
  name                  = "${var.service_name}-psc-backend-armor"
  protocol              = "HTTP"
  port_name             = "http"
  timeout_sec           = 30
  enable_cdn            = var.enable_cdn
  security_policy       = google_compute_security_policy.security_policy[0].id
  
  backend {
    group = google_compute_region_network_endpoint_group.psc_neg.id
  }

  health_checks = [google_compute_health_check.psc_health_check.id]

  # CDN configuration if enabled
  dynamic "cdn_policy" {
    for_each = var.enable_cdn ? [1] : []
    content {
      cache_mode        = "CACHE_ALL_STATIC"
      default_ttl       = 300
      max_ttl          = 86400
      negative_caching  = true

      cache_key_policy {
        include_host         = true
        include_protocol     = true
        include_query_string = false
      }
    }
  }
}