# Outputs for the standalone service infrastructure

output "project_id" {
  description = "Google Cloud Project ID"
  value       = var.project_id
}

output "region" {
  description = "Google Cloud region"
  value       = var.region
}

output "service_name" {
  description = "Name of the deployed service"
  value       = var.service_name
}

# Network Outputs
output "vpc_network_name" {
  description = "Name of the VPC network"
  value       = google_compute_network.main.name
}

output "vpc_network_id" {
  description = "ID of the VPC network"
  value       = google_compute_network.main.id
}

output "app_subnet_name" {
  description = "Name of the application subnet"
  value       = google_compute_subnetwork.app_subnet.name
}

output "app_subnet_cidr" {
  description = "CIDR range of the application subnet"
  value       = google_compute_subnetwork.app_subnet.ip_cidr_range
}

# Database Outputs
output "database_instance_name" {
  description = "Cloud SQL instance name"
  value       = google_sql_database_instance.main.name
}

output "database_connection_name" {
  description = "Cloud SQL instance connection name"
  value       = google_sql_database_instance.main.connection_name
}

output "database_private_ip" {
  description = "Private IP address of the database instance"
  value       = google_sql_database_instance.main.private_ip_address
  sensitive   = true
}

output "database_name" {
  description = "Application database name"
  value       = google_sql_database.app_db.name
}

# Cloud Run Outputs
output "cloud_run_service_url" {
  description = "URL of the Cloud Run service"
  value       = google_cloud_run_v2_service.app_service.uri
}

output "cloud_run_service_name" {
  description = "Name of the Cloud Run service"
  value       = google_cloud_run_v2_service.app_service.name
}

# Load Balancer Outputs
output "load_balancer_ip" {
  description = "External IP address of the load balancer"
  value       = google_compute_global_address.lb_ip.address
}

output "load_balancer_dns_name" {
  description = "DNS name for the load balancer (if domain is configured)"
  value       = var.domain_name != "" ? var.domain_name : "Use the IP address: ${google_compute_global_address.lb_ip.address}"
}

# Service Account Outputs
output "service_account_email" {
  description = "Email of the application service account"
  value       = google_service_account.app_service_account.email
}

# Secret Manager Outputs
output "db_password_secret_id" {
  description = "Secret Manager secret ID for database password"
  value       = google_secret_manager_secret.db_password.secret_id
}

# VPC Connector Output
output "vpc_connector_name" {
  description = "Name of the VPC Access Connector"
  value       = google_vpc_access_connector.connector.name
}

# SSL Certificate Output
output "ssl_certificate_name" {
  description = "Name of the managed SSL certificate (if domain is configured)"
  value       = var.domain_name != "" ? google_compute_managed_ssl_certificate.ssl_cert[0].name : "No SSL certificate (no domain configured)"
}

# Connection Information
output "connection_info" {
  description = "Connection information for the deployed service"
  value = {
    http_url  = "http://${google_compute_global_address.lb_ip.address}"
    https_url = var.domain_name != "" ? "https://${var.domain_name}" : "HTTPS not configured (no domain name provided)"
    cloud_run_direct_url = google_cloud_run_v2_service.app_service.uri
  }
}

# Resource Summary
output "resource_summary" {
  description = "Summary of deployed resources"
  value = {
    vpc_network       = google_compute_network.main.name
    cloud_run_service = google_cloud_run_v2_service.app_service.name
    database_instance = google_sql_database_instance.main.name
    load_balancer_ip  = google_compute_global_address.lb_ip.address
    service_account   = google_service_account.app_service_account.email
  }
}