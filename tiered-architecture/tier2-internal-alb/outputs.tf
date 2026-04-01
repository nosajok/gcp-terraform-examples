# Outputs for Tier 2: Internal ALB + Cloud Run Services

# Domain Information
output "domain_name" {
  description = "Domain name"
  value       = var.domain_name
}

output "project_id" {
  description = "Project ID"
  value       = var.project_id
}

output "region" {
  description = "Region"
  value       = var.region
}

# Network Information
output "vpc_network_id" {
  description = "VPC network ID"
  value       = google_compute_network.domain_vpc.id
}

output "subnet_id" {
  description = "Domain subnet ID"
  value       = google_compute_subnetwork.domain_subnet.id
}

# Cloud Run Services
output "cloud_run_services" {
  description = "Map of Cloud Run service names to their URLs"
  value = {
    for service_key, service in google_cloud_run_v2_service.domain_services :
    service_key => {
      name = service.name
      url  = service.uri
    }
  }
}

output "service_count" {
  description = "Number of Cloud Run services in this domain"
  value       = length(var.services)
}

# Internal Load Balancer
output "internal_alb_ip" {
  description = "Internal Application Load Balancer IP address"
  value       = google_compute_address.internal_lb_ip.address
  sensitive   = true
}

output "internal_alb_forwarding_rule" {
  description = "Internal ALB forwarding rule name"
  value       = google_compute_forwarding_rule.internal_alb.name
}

# PSC Service Attachment - This is what Tier 1 GLCBs connect to
output "psc_service_attachment_uri" {
  description = "PSC Service Attachment URI for Tier 1 GLCBs to connect"
  value       = google_compute_service_attachment.domain_psc_attachment.id
}

output "psc_service_attachment_name" {
  description = "PSC Service Attachment name"
  value       = google_compute_service_attachment.domain_psc_attachment.name
}

# Routing Information
output "routing_summary" {
  description = "Summary of routing configuration"
  value = {
    default_service = var.default_service
    host_rules_count = length(var.host_rules)
    path_matchers_count = length(var.path_matchers)
    backend_services_count = length(google_compute_region_backend_service.service_backends)
  }
}

# Service Account
output "domain_service_account_email" {
  description = "Service account email for domain services"
  value       = google_service_account.domain_services_sa.email
}

# Connection Information for Troubleshooting
output "connection_info" {
  description = "Information for connecting and testing"
  value = {
    internal_alb_ip = google_compute_address.internal_lb_ip.address
    psc_attachment_uri = google_compute_service_attachment.domain_psc_attachment.id
    vpc_network = google_compute_network.domain_vpc.name
    services = {
      for service_key, service in google_cloud_run_v2_service.domain_services :
      service_key => service.uri
    }
  }
  sensitive = true
}

# Resource Summary for Billing/Monitoring
output "resource_summary" {
  description = "Summary of deployed resources"
  value = {
    cloud_run_services = length(google_cloud_run_v2_service.domain_services)
    backend_services = length(google_compute_region_backend_service.service_backends)
    network_endpoint_groups = length(google_compute_region_network_endpoint_group.service_negs)
    internal_load_balancer = 1
    psc_service_attachment = 1
    vpc_network = 1
    vpc_connector = 1
  }
}