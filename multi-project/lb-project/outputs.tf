# Outputs for the load balancer project

# Project Information
output "lb_project_id" {
  description = "Load balancer project ID"
  value       = var.lb_project_id
}

output "region" {
  description = "Deployment region"
  value       = var.region
}

output "service_name" {
  description = "Service name"
  value       = var.service_name
}

output "domain_name" {
  description = "Configured domain name"
  value       = var.domain_name
}

# Load Balancer Information
output "external_lb_ip" {
  description = "External IP address of the load balancer"
  value       = google_compute_global_address.external_lb_ip.address
}

output "https_url" {
  description = "HTTPS URL for accessing the service"
  value       = "https://${var.domain_name}"
}

output "http_url" {
  description = "HTTP URL (will redirect to HTTPS)"
  value       = "http://${var.domain_name}"
}

# SSL Certificate Information
output "ssl_certificate_name" {
  description = "Name of the managed SSL certificate"
  value       = google_compute_managed_ssl_certificate.ssl_cert.name
}

output "ssl_certificate_id" {
  description = "ID of the managed SSL certificate"
  value       = google_compute_managed_ssl_certificate.ssl_cert.id
}

# PSC Endpoint Information
output "psc_endpoint_ip" {
  description = "IP address of the PSC endpoint"
  value       = google_compute_address.psc_endpoint_ip.address
  sensitive   = true
}

output "psc_endpoint_forwarding_rule" {
  description = "PSC endpoint forwarding rule name"
  value       = google_compute_forwarding_rule.psc_endpoint.name
}

output "psc_service_attachment_uri" {
  description = "Connected PSC Service Attachment URI"
  value       = var.psc_service_attachment_uri
}

# Backend Service Information
output "backend_service_name" {
  description = "Name of the backend service"
  value       = var.enable_cloud_armor ? google_compute_backend_service.psc_backend_with_armor[0].name : google_compute_backend_service.psc_backend.name
}

output "cdn_enabled" {
  description = "Whether CDN is enabled"
  value       = var.enable_cdn
}

# Security Information
output "cloud_armor_enabled" {
  description = "Whether Cloud Armor is enabled"
  value       = var.enable_cloud_armor
}

output "security_policy_name" {
  description = "Name of the Cloud Armor security policy (if enabled)"  
  value       = var.enable_cloud_armor ? google_compute_security_policy.security_policy[0].name : "Not enabled"
}

# Network Information
output "lb_vpc_name" {
  description = "Name of the load balancer VPC"
  value       = google_compute_network.lb_vpc.name
}

output "psc_endpoint_subnet_name" {
  description = "Name of the PSC endpoint subnet"
  value       = google_compute_subnetwork.psc_endpoint_subnet.name
}

# DNS Configuration Instructions
output "dns_configuration" {
  description = "DNS configuration instructions"
  value = {
    instruction = "Configure your DNS provider to point '${var.domain_name}' to IP address '${google_compute_global_address.external_lb_ip.address}'"
    record_type = "A"
    name        = var.domain_name
    value       = google_compute_global_address.external_lb_ip.address
    ttl         = 300
  }
}

# Monitoring URLs
output "monitoring_urls" {
  description = "URLs for monitoring the service in Google Cloud Console"
  value = {
    load_balancer      = "https://console.cloud.google.com/net-services/loadbalancing/loadBalancers/details/${google_compute_url_map.external_url_map.name}?project=${var.lb_project_id}"
    ssl_certificate    = "https://console.cloud.google.com/net-services/loadbalancing/advanced/sslCertificateDetails/${google_compute_managed_ssl_certificate.ssl_cert.name}?project=${var.lb_project_id}"
    backend_service    = "https://console.cloud.google.com/net-services/loadbalancing/advanced/backendServices/details/${var.enable_cloud_armor ? google_compute_backend_service.psc_backend_with_armor[0].name : google_compute_backend_service.psc_backend.name}?project=${var.lb_project_id}"
    psc_endpoint      = "https://console.cloud.google.com/networking/privateserviceconnect/endpoints?project=${var.lb_project_id}"
    cloud_armor       = var.enable_cloud_armor ? "https://console.cloud.google.com/net-security/securitypolicies/details/${google_compute_security_policy.security_policy[0].name}?project=${var.lb_project_id}" : "Not enabled"
  }
}

# Connection Test Information
output "connection_test_commands" {
  description = "Commands to test the PSC connection and service"
  value = {
    test_https_service = "curl -I https://${var.domain_name}"
    test_http_redirect = "curl -I http://${var.domain_name}"
    check_ssl_cert     = "openssl s_client -connect ${var.domain_name}:443 -servername ${var.domain_name} < /dev/null"
  }
}

# Architecture Summary
output "architecture_summary" {
  description = "Summary of the multi-project architecture"
  value = {
    architecture_pattern = "Multi-Project: External HTTPS LB → PSC Endpoint → Service Project"
    lb_project           = var.lb_project_id
    external_ip          = google_compute_global_address.external_lb_ip.address
    domain              = var.domain_name
    psc_connection      = "Connected via Private Service Connect"
    ssl_enabled         = true
    cdn_enabled         = var.enable_cdn
    cloud_armor_enabled = var.enable_cloud_armor
  }
}