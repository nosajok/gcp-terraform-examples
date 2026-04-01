# Outputs for simplified HTTPS Load Balancer → Cloud Run setup

# Service Information
output "service_name" {
  description = "Name of the deployed Cloud Run service"
  value       = google_cloud_run_v2_service.app.name
}

output "service_url" {
  description = "Direct URL of the Cloud Run service"
  value       = google_cloud_run_v2_service.app.uri
}

output "domain_name" {
  description = "Domain name configured for the service"
  value       = var.domain_name
}

# Load Balancer Information
output "load_balancer_ip" {
  description = "External IP address of the load balancer"
  value       = google_compute_global_address.lb_ip.address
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

output "ssl_certificate_status" {
  description = "Status of the SSL certificate"
  value       = google_compute_managed_ssl_certificate.ssl_cert.managed[0].status
}

# Backend Service Information
output "backend_service_name" {
  description = "Name of the backend service"
  value       = google_compute_backend_service.app_backend.name
}

output "cdn_enabled" {
  description = "Whether CDN is enabled for the backend service"
  value       = var.enable_cdn
}

# Network Endpoint Group Information
output "network_endpoint_group_name" {
  description = "Name of the serverless Network Endpoint Group"
  value       = google_compute_region_network_endpoint_group.cloud_run_neg.name
}

# DNS Configuration Instructions
output "dns_configuration" {
  description = "DNS configuration instructions"
  value = {
    instruction = "Configure your DNS provider to point '${var.domain_name}' to IP address '${google_compute_global_address.lb_ip.address}'"
    record_type = "A"
    name        = var.domain_name
    value       = google_compute_global_address.lb_ip.address
    ttl         = 300
  }
}

# Monitoring URLs
output "monitoring_urls" {
  description = "URLs for monitoring the service in Google Cloud Console"
  value = {
    cloud_run_service = "https://console.cloud.google.com/run/detail/${var.region}/${google_cloud_run_v2_service.app.name}/metrics?project=${var.project_id}"
    load_balancer     = "https://console.cloud.google.com/net-services/loadbalancing/loadBalancers/details/${google_compute_url_map.app_url_map.name}?project=${var.project_id}"
    ssl_certificate   = "https://console.cloud.google.com/net-services/loadbalancing/advanced/sslCertificateDetails/${google_compute_managed_ssl_certificate.ssl_cert.name}?project=${var.project_id}"
  }
}

# Health Check Information
output "health_check_url" {
  description = "Health check endpoint"
  value       = "https://${var.domain_name}${var.health_check_path}"
}

# Deployment Summary
output "deployment_summary" {
  description = "Summary of the deployed architecture"
  value = {
    architecture    = "Client → HTTPS → External Application Load Balancer → Cloud Run"
    domain         = var.domain_name
    ip_address     = google_compute_global_address.lb_ip.address
    cloud_run_service = google_cloud_run_v2_service.app.name
    ssl_enabled    = true
    cdn_enabled    = var.enable_cdn
    auto_scaling   = "Yes (${var.min_instances}-${var.max_instances} instances)"
    container_image = var.container_image
  }
}