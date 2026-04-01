# Outputs for Tier 1: Global Load Balancer Federation

# Load Balancer Information
output "load_balancer_ip" {
  description = "External IP address of the Global Load Balancer"
  value       = google_compute_global_address.gclb_ip.address
}

output "load_balancer_name" {
  description = "Name of the Global Load Balancer"
  value       = local.gclb_name
}

# DNS Configuration
output "dns_records" {
  description = "DNS records to create for the domains"
  value = {
    primary_domain = {
      name   = var.primary_domain
      type   = "A"
      value  = google_compute_global_address.gclb_ip.address
    }
    domain_records = {
      for config in var.domain_configs :
      config.domain => [
        for hostname in config.hostnames : {
          name   = hostname
          type   = "A"
          value  = google_compute_global_address.gclb_ip.address
        }
      ]
    }
  }
}

# SSL Certificate Information
output "ssl_certificate" {
  description = "SSL certificate information"
  value = {
    name    = google_compute_managed_ssl_certificate.ssl_cert.name
    domains = google_compute_managed_ssl_certificate.ssl_cert.managed[0].domains
    status  = google_compute_managed_ssl_certificate.ssl_cert.managed[0].status
  }
}

# Backend Service Information
output "backend_services" {
  description = "Backend services and their PSC connections"
  value = {
    for domain, backend in google_compute_backend_service.domain_backends :
    domain => {
      name                       = backend.name
      psc_service_attachment_uri = local.backend_service_configs[domain].psc_service_attachment_uri
      region                    = local.backend_service_configs[domain].region
      project_id               = local.backend_service_configs[domain].project_id
    }
  }
}

# PSC Endpoint Information
output "psc_endpoints" {
  description = "PSC Network Endpoint Groups connecting to Tier 2"
  value = {
    for domain, neg in google_compute_global_network_endpoint_group.psc_negs :
    domain => {
      name = neg.name
      type = neg.network_endpoint_type
      id   = neg.id
    }
  }
}

# Health Check Information
output "health_checks" {
  description = "Health check configuration for PSC endpoints"
  value = {
    for domain, hc in google_compute_health_check.psc_health_checks :
    domain => {
      name = hc.name
      path = hc.http_health_check[0].request_path
      port = hc.http_health_check[0].port
    }
  }
}

# Access URLs
output "access_urls" {
  description = "URLs for accessing the application"
  value = {
    https_url = "https://${var.primary_domain}"
    domain_urls = {
      for config in var.domain_configs :
      config.domain => [
        for hostname in config.hostnames :
        "https://${hostname}"
      ]
    }
  }
}

# Load Balancer Configuration Summary  
output "configuration_summary" {
  description = "Summary of load balancer configuration"
  value = {
    total_domains          = length(var.domain_configs)
    default_domain        = var.default_domain
    cdn_enabled           = var.enable_cdn
    cloud_armor_enabled   = var.enable_cloud_armor
    rate_limit_threshold  = var.rate_limit_threshold
    ssl_domains_count     = length(local.all_domains)
    environment          = var.environment
    region               = var.region
  }
}

# Monitoring and Management URLs
output "monitoring_urls" {
  description = "Google Cloud Console URLs for monitoring"
  value = {
    load_balancer_console = "https://console.cloud.google.com/net-services/loadbalancing/details/http/${local.gclb_name}?project=${var.project_id}"
    ssl_certificate_console = "https://console.cloud.google.com/net-services/loadbalancing/advanced/sslCertificates/details/${local.ssl_cert_name}?project=${var.project_id}"
    cloud_armor_console = var.enable_cloud_armor ? "https://console.cloud.google.com/net-security/securitypolicies/details/${local.gclb_name}-security-policy?project=${var.project_id}" : null
  }
}

# Security Policy Information
output "security_policy" {
  description = "Cloud Armor security policy details"
  value = var.enable_cloud_armor ? {
    name                = google_compute_security_policy.cloud_armor[0].name
    rate_limit_enabled  = var.rate_limit_threshold > 0
    rate_limit_threshold = var.rate_limit_threshold
  } : null
}

# Resource Summary for Billing
output "resource_summary" {
  description = "Summary of deployed resources for cost tracking"
  value = {
    global_load_balancer     = 1
    backend_services        = length(google_compute_backend_service.domain_backends) + 1  # +1 for default
    network_endpoint_groups = length(google_compute_global_network_endpoint_group.psc_negs)
    health_checks          = length(google_compute_health_check.psc_health_checks)
    ssl_certificates       = 1
    forwarding_rules       = 2  # HTTP and HTTPS
    psc_endpoints          = length(google_compute_network_endpoint.psc_endpoints)
    security_policies      = var.enable_cloud_armor ? 1 : 0
  }
}

# Deployment Status
output "deployment_status" {
  description = "Deployment status information"
  value = {
    load_balancer_ready = google_compute_global_forwarding_rule.gclb_https.id != null
    ssl_certificate_provisioning = google_compute_managed_ssl_certificate.ssl_cert.managed[0].status != "ACTIVE"
    total_psc_connections = length(var.domain_configs)
    deployment_timestamp = timestamp()
  }
}

# Connection Test Commands
output "test_commands" {
  description = "Commands to test the deployment"
  value = {
    curl_test = "curl -v https://${var.primary_domain}"
    domain_tests = {
      for config in var.domain_configs :
      config.domain => "curl -v https://${config.hostnames[0]}"
    }
    ssl_certificate_check = "echo | openssl s_client -servername ${var.primary_domain} -connect ${var.primary_domain}:443 2>/dev/null | openssl x509 -noout -dates"
  }
}