# Architecture: Client → HTTPS → External Application Load Balancer → Cloud Run

This architecture provides a secure, scalable, and managed solution for serving web applications on Google Cloud Platform.

## Architecture Components

```
Internet Client
       ↓ (HTTPS/443)
External Application Load Balancer
  ├── Global IP Address
  ├── HTTPS Target Proxy  
  ├── SSL Certificate (Managed)
  └── URL Map
       ↓ (HTTP/Internal)
Cloud Run Service
  ├── Automatic Scaling
  ├── Container Runtime
  └── Private Networking (VPC)
```

## Key Benefits

1. **Global Load Balancing**: Automatically routes traffic to the nearest healthy backend
2. **SSL/TLS Termination**: Managed SSL certificates with automatic renewal
3. **Automatic Scaling**: Cloud Run scales from 0 to thousands of instances based on demand
4. **High Availability**: Multi-region deployment with automatic failover
5. **Security**: HTTPS encryption, private networking, and managed security updates

## Traffic Flow

1. **Client Request**: User makes HTTPS request to your domain
2. **Load Balancer**: Global Load Balancer receives request at edge location closest to user
3. **SSL Termination**: Load balancer terminates SSL and validates certificate
4. **Backend Routing**: Request routed to Cloud Run service via Network Endpoint Group
5. **Container Processing**: Cloud Run instance processes request and returns response
6. **Response**: Response sent back through load balancer to client

## Terraform Resources Mapping

### Load Balancer Components
- `google_compute_global_address.lb_ip` - Static external IP
- `google_compute_managed_ssl_certificate.ssl_cert` - Managed SSL certificate
- `google_compute_target_https_proxy.app_https_proxy` - HTTPS proxy
- `google_compute_url_map.app_url_map` - Routing rules
- `google_compute_global_forwarding_rule.https_rule` - HTTPS listener (443)
- `google_compute_backend_service.app_backend` - Backend configuration

### Cloud Run Integration
- `google_compute_region_network_endpoint_group.cloud_run_neg` - Serverless NEG
- `google_cloud_run_v2_service.app_service` - Cloud Run service

## Configuration Highlights

### SSL Certificate Management
```hcl
resource "google_compute_managed_ssl_certificate" "ssl_cert" {
  name = "${var.service_name}-ssl-cert"
  managed {
    domains = [var.domain_name]  # Your domain here
  }
}
```

### Load Balancer Setup
```hcl
resource "google_compute_global_forwarding_rule" "https_rule" {
  name       = "${var.service_name}-https-rule"
  port_range = "443"
  target     = google_compute_target_https_proxy.app_https_proxy.id
  ip_address = google_compute_global_address.lb_ip.address
}
```

### Cloud Run Backend
```hcl
resource "google_compute_region_network_endpoint_group" "cloud_run_neg" {
  name                  = "${var.service_name}-neg"
  network_endpoint_type = "SERVERLESS"
  
  cloud_run {
    service = google_cloud_run_v2_service.app_service.name
  }
}
```

## Deployment Steps

1. **Configure Variables**: Set your domain in `terraform.tfvars`
2. **Deploy Infrastructure**: Run `terraform apply`
3. **DNS Configuration**: Point your domain to the load balancer IP
4. **SSL Provisioning**: Wait for Google to provision the SSL certificate (5-10 minutes)
5. **Test**: Access your service via HTTPS

## Security Features

- **HTTPS Enforcement**: All traffic encrypted in transit
- **Managed SSL**: Automatic certificate provisioning and renewal
- **Private Networking**: Cloud Run instances in private VPC
- **IAM Integration**: Service accounts with least privilege
- **Secret Management**: Database credentials in Secret Manager

## Monitoring and Observability

- **Load Balancer Metrics**: Request count, latency, error rates
- **Cloud Run Metrics**: Instance count, memory usage, request processing
- **SSL Certificate Status**: Automatic monitoring of certificate health
- **Uptime Monitoring**: Global availability checks

## Cost Optimization

- **Pay-per-use**: Cloud Run charges only for actual requests
- **Global Caching**: Load balancer can cache static content
- **Auto-scaling**: Scales to zero when no traffic
- **Efficient Routing**: Reduces cross-region traffic costs