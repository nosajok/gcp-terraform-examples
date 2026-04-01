# Terraform Service Examples

This repository contains Terraform configurations for deploying standalone services on Google Cloud Platform with different architectural patterns.

## Architecture Overview

Both examples implement the same core architecture:

```
Client -(HTTPS)-> External Application Load Balancer -> Cloud Run
```

This provides:
- **Global Load Balancing** with automatic SSL termination
- **Managed SSL Certificates** with automatic renewal  
- **Auto-scaling Cloud Run** services
- **CDN integration** for improved performance
- **HTTP to HTTPS redirects**

## Two Examples Provided

### 1. Full-Featured Example (`main.tf`)
A comprehensive production-ready setup including:
- **Cloud Run** - Containerized application service
- **Cloud SQL** - Managed PostgreSQL database
- **VPC Network** - Private networking with subnets
- **Secret Manager** - Secure credential storage
- **Service Accounts** - IAM with least privilege
- **Load Balancer** - HTTPS with managed SSL
- **Firewall Rules** - Network security controls
- **VPC Connector** - Private connectivity between services

### 2. Simplified Example (`simplified-*.tf`)
A minimal setup focused on the core HTTPS → Load Balancer → Cloud Run pattern:
- **Cloud Run** - Application service only
- **Load Balancer** - HTTPS with SSL termination
- **CDN** - Optional content delivery network
- **Health Checks** - Application monitoring

## Quick Start

### Option 1: Simplified Setup (Recommended for getting started)

```bash
# 1. Use the simplified configuration files
cp simplified.tfvars.example terraform.tfvars

# 2. Edit terraform.tfvars
project_id   = "your-gcp-project-id"
service_name = "my-app"
domain_name  = "myapp.example.com"

# 3. Use simplified Terraform files
cp simplified-main.tf main.tf
cp simplified-variables.tf variables.tf
cp simplified-outputs.tf outputs.tf

# 4. Deploy
terraform init
terraform plan
terraform apply
```

### Option 2: Full-Featured Setup

```bash
# 1. Copy and configure variables
cp terraform.tfvars.example terraform.tfvars

# 2. Edit terraform.tfvars with your values
# Set project_id, db_password, and other required variables

# 3. Deploy
terraform init
terraform plan
terraform apply
```

## Prerequisites

1. **Google Cloud Project** with billing enabled
2. **Domain Name** that you control
3. **Terraform** >= 1.0 installed
4. **Google Cloud CLI** configured with appropriate permissions

### Required GCP APIs
The Terraform will automatically enable:
- Cloud Run API
- Compute Engine API
- Cloud SQL API (full version only)
- VPC Access API (full version only)
- Secret Manager API (full version only)

### Required IAM Permissions
Your service account or user needs:
- `roles/editor` or equivalent granular permissions
- `roles/iam.serviceAccountCreator`
- `roles/serviceusage.serviceUsageAdmin`

## Configuration

### Required Variables (Both Examples)
```hcl
project_id   = "your-gcp-project-id"
service_name = "my-app"            # Used for resource naming
domain_name  = "myapp.example.com" # For SSL certificate
```

### Key Differences

| Feature | Simplified | Full-Featured |
|---------|------------|---------------|
| **Database** | ❌ Not included | ✅ Cloud SQL PostgreSQL |
| **VPC Networking** | ❌ Uses default | ✅ Custom VPC with private networking |
| **Secret Management** | ❌ Not included | ✅ Secret Manager integration |
| **Security** | ⚠️ Basic | ✅ Enhanced with service accounts, firewall rules |
| **Complexity** | 🟢 Simple | 🟡 Production-ready |
| **Cost** | 💰 Lower | 💰💰 Higher (includes database) |

## Post-Deployment Steps

1. **Configure DNS**: Point your domain to the load balancer IP
   ```bash
   # Get the IP address
   terraform output load_balancer_ip
   
   # Add A record: myapp.example.com -> [IP_ADDRESS]
   ```

2. **Wait for SSL Certificate**: Google needs to verify domain ownership
   ```bash
   # Check certificate status
   terraform output ssl_certificate_status
   ```

3. **Test Your Service**:
   ```bash
   curl https://myapp.example.com
   ```

## Customization

### Change Container Image
```hcl
container_image = "gcr.io/your-project/your-app:latest"
```

### Configure Auto-scaling
```hcl
min_instances = 0   # Scale to zero when no traffic
max_instances = 100 # Handle up to 100 concurrent containers
```

### Enable CDN (Simplified version)
```hcl
enable_cdn = true
```

### Add Environment Variables
```hcl
environment_variables = {
  NODE_ENV = "production"
  API_URL  = "https://api.example.com"
}
```

## Monitoring

Access monitoring dashboards:
```bash
terraform output monitoring_urls
```

Key metrics to monitor:
- **Request latency** - Response time at load balancer
- **Error rate** - 4xx/5xx responses
- **Instance count** - Active Cloud Run instances
- **SSL certificate expiry** - Automatic renewal status

## Security Best Practices

### Full-Featured Version
- ✅ Private networking with VPC
- ✅ Database credentials in Secret Manager  
- ✅ Service accounts with minimal permissions
- ✅ Firewall rules restricting access

### Simplified Version
- ⚠️ Uses default networking (less secure)
- ⚠️ No database encryption at rest configuration
- ✅ HTTPS enforced with managed certificates

## Cost Optimization

- **Set min_instances = 0** to scale to zero
- **Use smaller CPU/memory** for development
- **Disable CDN** for internal applications
- **Use regional load balancer** if global isn't needed

## Troubleshooting

### SSL Certificate Issues
```bash
# Check certificate status
gcloud compute ssl-certificates describe [CERT_NAME] --global

# Common issue: DNS not properly configured
# Verify: dig myapp.example.com
```

### Cloud Run Deployment Issues
```bash
# Check service logs
gcloud logging read "resource.type=cloud_run_revision"

# Verify container starts correctly
docker run -p 8080:8080 [YOUR_IMAGE]
```

### Load Balancer Health Checks
```bash
# Test health check endpoint
curl https://myapp.example.com/

# Check backend health
gcloud compute backend-services get-health [BACKEND_NAME] --global
```

## Clean Up

```bash
terraform destroy
```

**Note**: Some resources like SSL certificates may take time to be fully removed.

## File Structure

```
├── main.tf                    # Full-featured configuration
├── variables.tf               # Full-featured variables
├── outputs.tf                 # Full-featured outputs  
├── terraform.tfvars.example   # Full-featured example config
├── simplified-main.tf         # Simplified configuration
├── simplified-variables.tf    # Simplified variables
├── simplified-outputs.tf      # Simplified outputs
├── simplified.tfvars.example  # Simplified example config
├── ARCHITECTURE.md           # Detailed architecture documentation
└── README.md                 # This file
```

## Next Steps

- **Production Hardening**: Add Cloud Armor, implement proper logging
- **CI/CD Integration**: Automate deployments with Cloud Build
- **Multi-Environment**: Use Terraform workspaces for dev/staging/prod
- **Database Migrations**: Implement automated schema management
- **Monitoring**: Set up alerting with Cloud Monitoring