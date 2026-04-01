# Tier 1: Global Load Balancer Federation
# This component creates external GLCBs that connect to multiple Tier 2 Internal ALBs via PSC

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

# Local variables for resource naming and configuration
locals {
  # Generate resource names
  gclb_name = "${var.environment}-${var.region}-gclb"
  
  # SSL certificate names
  ssl_cert_name = "${var.environment}-ssl-cert"
  
  # Backend service configurations - maps domain to PSC endpoint
  backend_service_configs = {
    for domain_config in var.domain_configs :
    domain_config.domain => {
      psc_service_attachment_uri = domain_config.psc_service_attachment_uri
      region                    = domain_config.region
      project_id               = domain_config.project_id
    }
  }
  
  # All domains for SSL certificate
  all_domains = concat(
    [var.primary_domain],
    flatten([for config in var.domain_configs : config.hostnames])
  )
}

# Enable required Google Cloud APIs
resource "google_project_service" "apis" {
  for_each = toset([
    "compute.googleapis.com",
    "certificatemanager.googleapis.com",
    "dns.googleapis.com"
  ])
  
  project = var.project_id
  service = each.value
  
  timeouts {
    create = "30m"
    update = "40m"
  }
  
  disable_dependent_services = false
  disable_on_destroy         = false
}

# Wait for APIs to be fully enabled
resource "time_sleep" "wait_for_apis" {
  depends_on      = [google_project_service.apis]
  create_duration = "60s"
}

# Static IP address for the Global Load Balancer
resource "google_compute_global_address" "gclb_ip" {
  name       = "${local.gclb_name}-ip"
  project    = var.project_id
  ip_version = "IPV4"
  
  depends_on = [time_sleep.wait_for_apis]
}

# Create PSC endpoints for each domain (connects to Tier 2 Internal ALBs)
resource "google_compute_network_endpoint" "psc_endpoints" {
  for_each = local.backend_service_configs
  
  project                = var.project_id
  network_endpoint_group = google_compute_global_network_endpoint_group.psc_negs[each.key].name
  instance               = each.value.psc_service_attachment_uri
  port                   = 80
  
  depends_on = [time_sleep.wait_for_apis]
}

# Network Endpoint Groups for PSC (one per domain)
resource "google_compute_global_network_endpoint_group" "psc_negs" {
  for_each = local.backend_service_configs
  
  name                  = "${each.key}-psc-neg"
  project              = var.project_id
  network_endpoint_type = "PRIVATE_SERVICE_CONNECT"
  
  depends_on = [time_sleep.wait_for_apis]
}

# Backend services (one per domain) - connects to Tier 2 via PSC
resource "google_compute_backend_service" "domain_backends" {
  for_each = local.backend_service_configs
  
  name     = "${each.key}-backend"
  project  = var.project_id
  protocol = "HTTP"
  
  # Connection draining timeout
  timeout_sec = 30
  
  # PSC backend configuration
  backend {
    group = google_compute_global_network_endpoint_group.psc_negs[each.key].id
  }
  
  # Health check for PSC endpoint
  health_checks = [google_compute_health_check.psc_health_checks[each.key].id]
  
  # Load balancing configuration
  load_balancing_scheme = "EXTERNAL"
  
  # CDN configuration (optional)
  dynamic "cdn_policy" {
    for_each = var.enable_cdn ? [1] : []
    content {
      cache_mode                   = "CACHE_ALL_STATIC"
      default_ttl                 = 3600
      max_ttl                     = 86400
      client_ttl                  = 3600
      negative_caching           = true
      serve_while_stale          = 86400
      
      cache_key_policy {
        include_host           = true
        include_protocol       = true
        include_query_string   = false
        query_string_whitelist = []
      }
    }
  }
  
  # Security policy (Cloud Armor)
  dynamic "security_policy" {
    for_each = var.enable_cloud_armor ? [google_compute_security_policy.cloud_armor[0].id] : []
    content {
      name = security_policy.value
    }
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# Health checks for PSC endpoints
resource "google_compute_health_check" "psc_health_checks" {
  for_each = local.backend_service_configs
  
  name     = "${each.key}-psc-health-check"
  project  = var.project_id
  
  # Check interval and timeout
  check_interval_sec  = 30
  timeout_sec        = 10
  healthy_threshold   = 2
  unhealthy_threshold = 3
  
  # HTTP health check configuration
  http_health_check {
    port               = 80
    request_path       = var.health_check_path
    proxy_header       = "NONE"
    port_specification = "USE_FIXED_PORT"
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# Default backend service (fallback)
resource "google_compute_backend_service" "default_backend" {
  name     = "${local.gclb_name}-default-backend"
  project  = var.project_id
  protocol = "HTTP"
  
  # Simple HTTP backend for 404 responses
  backend {
    group = google_compute_global_network_endpoint_group.psc_negs[var.default_domain].id
  }
  
  health_checks = [google_compute_health_check.psc_health_checks[var.default_domain].id]
  
  depends_on = [time_sleep.wait_for_apis]
}

# Cloud Armor security policy (optional)
resource "google_compute_security_policy" "cloud_armor" {
  count = var.enable_cloud_armor ? 1 : 0
  
  name    = "${local.gclb_name}-security-policy"
  project = var.project_id
  
  # Default rule (allow all)
  rule {
    action   = "allow"
    priority = "2147483647"
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    description = "Default allow rule"
  }
  
  # Rate limiting rule
  dynamic "rule" {
    for_each = var.rate_limit_threshold > 0 ? [1] : []
    content {
      action   = "throttle"
      priority = "1000"
      match {
        versioned_expr = "SRC_IPS_V1"
        config {
          src_ip_ranges = ["*"]
        }
      }
      rate_limit_options {
        conform_action = "allow"
        exceed_action  = "deny(429)"
        enforce_on_key = "IP"
        rate_limit_threshold {
          count        = var.rate_limit_threshold
          interval_sec = 60
        }
      }
      description = "Rate limit rule"
    }
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# SSL certificate (managed by Google)
resource "google_compute_managed_ssl_certificate" "ssl_cert" {
  name    = local.ssl_cert_name
  project = var.project_id
  
  managed {
    domains = local.all_domains
  }
  
  lifecycle {
    create_before_destroy = true
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# URL Map - main routing configuration
resource "google_compute_url_map" "gclb_url_map" {
  name            = "${local.gclb_name}-url-map"
  project         = var.project_id
  default_service = google_compute_backend_service.default_backend.id
  
  # Host-based routing rules
  dynamic "host_rule" {
    for_each = var.domain_configs
    content {
      hosts        = host_rule.value.hostnames
      path_matcher = "${host_rule.value.domain}-matcher"
    }
  }
  
  # Path matchers for each domain
  dynamic "path_matcher" {
    for_each = var.domain_configs
    content {
      name            = "${path_matcher.value.domain}-matcher"
      default_service = google_compute_backend_service.domain_backends[path_matcher.value.domain].id
      
      # All paths go to the domain's backend (Tier 2 handles path routing)
      path_rule {
        paths   = ["/*"]
        service = google_compute_backend_service.domain_backends[path_matcher.value.domain].id
      }
    }
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# HTTPS Proxy
resource "google_compute_target_https_proxy" "gclb_https_proxy" {
  name             = "${local.gclb_name}-https-proxy"
  project          = var.project_id
  url_map          = google_compute_url_map.gclb_url_map.id
  ssl_certificates = [google_compute_managed_ssl_certificate.ssl_cert.id]
  
  # SSL policy for enhanced security (optional)
  dynamic "ssl_policy" {
    for_each = var.ssl_policy_name != null ? [var.ssl_policy_name] : []
    content {
      name = ssl_policy.value
    }
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# HTTP to HTTPS redirect proxy
resource "google_compute_target_http_proxy" "gclb_http_proxy" {
  name    = "${local.gclb_name}-http-proxy"
  project = var.project_id
  url_map = google_compute_url_map.gclb_redirect.id
  
  depends_on = [time_sleep.wait_for_apis]
}

# URL map for HTTP to HTTPS redirect
resource "google_compute_url_map" "gclb_redirect" {
  name    = "${local.gclb_name}-redirect"
  project = var.project_id
  
  default_url_redirect {
    https_redirect = true
    strip_query    = false
  }
  
  depends_on = [time_sleep.wait_for_apis]
}

# Global forwarding rule for HTTPS
resource "google_compute_global_forwarding_rule" "gclb_https" {
  name       = "${local.gclb_name}-https"
  project    = var.project_id
  target     = google_compute_target_https_proxy.gclb_https_proxy.id
  port_range = "443"
  ip_address = google_compute_global_address.gclb_ip.id
  
  depends_on = [time_sleep.wait_for_apis]
}

# Global forwarding rule for HTTP (redirect to HTTPS)
resource "google_compute_global_forwarding_rule" "gclb_http" {
  name       = "${local.gclb_name}-http"
  project    = var.project_id
  target     = google_compute_target_http_proxy.gclb_http_proxy.id
  port_range = "80"
  ip_address = google_compute_global_address.gclb_ip.id
  
  depends_on = [time_sleep.wait_for_apis]
}