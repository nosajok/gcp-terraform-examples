# Outputs for the service project

# Project Information
output "service_project_id" {
  description = "Service project ID"
  value       = var.service_project_id
}

output "region" {
  description = "Deployment region"
  value       = var.region
}

output "service_name" {
  description = "Service name"
  value       = var.service_name
}

# Network Information
output "service_vpc_name" {
  description = "Name of the service VPC"
  value       = google_compute_network.service_vpc.name
}

output "service_subnet_name" {
  description = "Name of the service subnet"
  value       = google_compute_subnetwork.service_subnet.name
}

output "proxy_subnet_name" {
  description = "Name of the proxy-only subnet (required for Internal ALB)"
  value       = google_compute_subnetwork.proxy_only.name
}

# Cloud Run Information
output "cloud_run_service_name" {
  description = "Name of the Cloud Run service"
  value       = google_cloud_run_v2_service.app.name
}

output "cloud_run_service_url" {
  description = "Direct URL of the Cloud Run service"
  value       = google_cloud_run_v2_service.app.uri
}

# Database Information
output "database_instance_name" {
  description = "Cloud SQL instance name"
  value       = google_sql_database_instance.main.name
}

output "database_connection_name" {
  description = "Cloud SQL instance connection name"
  value       = google_sql_database_instance.main.connection_name
}

# PSC Service Attachment Information
output "psc_service_attachment_uri" {
  description = "PSC Service Attachment URI for connecting from other projects"
  value       = google_compute_service_attachment.psc_service_attachment.id
}

output "psc_service_attachment_name" {
  description = "PSC Service Attachment name"
  value       = google_compute_service_attachment.psc_service_attachment.name
}

output "psc_service_attachment_connection_preference" {
  description = "PSC Service Attachment connection preference"
  value       = google_compute_service_attachment.psc_service_attachment.connection_preference
}

# Internal Load Balancer Information
output "internal_lb_ip" {
  description = "Internal load balancer IP address"
  value       = google_compute_address.internal_lb_ip.address
  sensitive   = true
}

output "internal_lb_forwarding_rule" {
  description = "Internal load balancer forwarding rule"
  value       = google_compute_forwarding_rule.internal_lb.id
}

# Service Account Information
output "cloud_run_service_account_email" {
  description = "Email of the Cloud Run service account"
  value       = google_service_account.cloud_run_sa.email
}

# Connection Instructions
output "connection_info" {
  description = "Information needed to connect from the LB project"
  value = {
    psc_service_attachment_uri = google_compute_service_attachment.psc_service_attachment.id
    region                     = var.region
    service_name              = var.service_name
    internal_lb_ip            = google_compute_address.internal_lb_ip.address
  }
}

# Resource Summary
output "resource_summary" {
  description = "Summary of deployed service project resources"
  value = {
    cloud_run_service      = google_cloud_run_v2_service.app.name
    database_instance      = google_sql_database_instance.main.name
    psc_service_attachment = google_compute_service_attachment.psc_service_attachment.name
    internal_load_balancer = google_compute_forwarding_rule.internal_lb.name
    vpc_network           = google_compute_network.service_vpc.name
  }
}