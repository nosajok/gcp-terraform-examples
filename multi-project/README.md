# Multi-Project Architecture: GCLB → PSC → Cloud Run

This Terraform configuration deploys a multi-project architecture where the Google Cloud Load Balancer (GCLB) is in one project and the Cloud Run service with database is in another project, connected securely via Private Service Connect (PSC).

## Architecture Overview

```
Internet Client
       ↓ (HTTPS/443)
┌─────────────────────────┐
│   Load Balancer Project │
│  - External HTTPS LB    │
│  - SSL Certificate      │
│  - PSC Endpoint         │
└─────────────────────────┘
       ↓ (PSC Connection)
┌─────────────────────────┐
│   Service Project       │
│  - Cloud Run Service    │
│  - Cloud SQL Database   │
│  - Internal Load Balancer │
│  - PSC Service Attachment │
└─────────────────────────┘
```

## Benefits of This Architecture

### Security
- **Network Isolation**: Services in separate projects with distinct network boundaries
- **Private Connectivity**: PSC provides private connection without exposing services to internet
- **Principle of Least Privilege**: Each project has only necessary permissions

### Operational
- **Separation of Concerns**: Load balancer team manages LB project, application team manages service project
- **Independent Scaling**: Each project can scale resources independently
- **Cost Management**: Clear cost allocation between infrastructure and application

### Compliance
- **Data Residency**: Database and application data stays in service project
- **Audit Trails**: Separate audit logs per project
- **Access Control**: Different IAM policies per project

## Project Structure

```
multi-project/
├── service-project/          # Cloud Run + Database + PSC Service Attachment
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
└── lb-project/               # External HTTPS LB + PSC Endpoint
    ├── main.tf
    ├── variables.tf
    ├── outputs.tf
    └── terraform.tfvars.example
```

## Prerequisites

### Projects and Permissions
1. **Two GCP Projects** with billing enabled
   - Service Project: Hosts Cloud Run and database
   - Load Balancer Project: Hosts external load balancer

2. **Required IAM Permissions**
   - `roles/editor` or equivalent granular permissions in both projects
   - `roles/iam.serviceAccountCreator`
   - `roles/serviceusage.serviceUsageAdmin`

3. **Domain Name** that you control for SSL certificate

### Tools
- **Terraform** >= 1.0
- **Google Cloud CLI** configured with appropriate permissions

## Deployment Steps

### Step 1: Deploy Service Project (Cloud Run + Database + PSC Service Attachment)

```bash
cd multi-project/service-project

# 1. Copy and configure variables
cp terraform.tfvars.example terraform.tfvars

# 2. Edit terraform.tfvars
service_project_id = "your-service-project-id"
service_name      = "my-web-app"
# ... other variables

# 3. Set database password via environment variable
export TF_VAR_db_password='your-secure-password-here'

# 4. Initialize and deploy
terraform init
terraform plan
terraform apply

# 5. Save the PSC Service Attachment URI for the next step
terraform output psc_service_attachment_uri
```

### Step 2: Deploy Load Balancer Project (External HTTPS LB + PSC Endpoint)

```bash
cd multi-project/lb-project

# 1. Copy and configure variables
cp terraform.tfvars.example terraform.tfvars

# 2. Edit terraform.tfvars
lb_project_id = "your-lb-project-id"
domain_name   = "myapp.example.com"
# Use the PSC Service Attachment URI from Step 1
psc_service_attachment_uri = "projects/your-service-project-id/regions/us-central1/serviceAttachments/..."

# 3. Initialize and deploy
terraform init
terraform plan
terraform apply

# 4. Get the external IP for DNS configuration
terraform output external_lb_ip
```

### Step 3: Configure DNS

```bash
# Get DNS configuration details from LB project
cd multi-project/lb-project
terraform output dns_configuration

# Configure your DNS provider to point your domain to the external IP
# Example: Create an A record
# Name: myapp.example.com
# Type: A
# Value: [EXTERNAL_IP_FROM_OUTPUT]
```

### Step 4: Wait for SSL Certificate Provisioning

```bash
# Check SSL certificate status
cd multi-project/lb-project
terraform output ssl_certificate_status

# Wait for status to show "ACTIVE" (usually 5-10 minutes)
```

### Step 5: Test the Service

```bash
# Test HTTPS access
curl -I https://myapp.example.com

# Test HTTP redirect
curl -I http://myapp.example.com

# Check SSL certificate
openssl s_client -connect myapp.example.com:443 -servername myapp.example.com < /dev/null
```

## Configuration Details

### Service Project Resources
- **VPC Network**: Isolated network for services
- **Cloud Run Service**: Containerized application
- **Cloud SQL Database**: Managed PostgreSQL instance
- **Internal Load Balancer**: Routes traffic to Cloud Run
- **PSC Service Attachment**: Exposes service to other projects
- **Service Accounts**: IAM for secure authentication
- **Secret Manager**: Secure credential storage

### Load Balancer Project Resources
- **External HTTPS Load Balancer**: Global load balancing
- **SSL Certificate**: Managed certificate with auto-renewal
- **PSC Endpoint**: Private connection to service project
- **Cloud Armor** (Optional): DDoS protection and WAF
- **Cloud CDN** (Optional): Global content caching

## Private Service Connect (PSC) Details

### PSC Service Attachment (Service Project)
- **Purpose**: Exposes the internal load balancer to other projects
- **Connection Policy**: Can be set to ACCEPT_AUTOMATIC or ACCEPT_MANUAL
- **NAT Subnets**: Required for PSC traffic handling
- **Consumer Projects**: Whitelist specific projects that can connect

### PSC Endpoint (Load Balancer Project)
- **Purpose**: Connects to PSC Service Attachment in service project
- **Network Endpoint Group**: Routes traffic to PSC endpoint
- **Health Checks**: Monitors service health through PSC connection

## Security Features

### Network Security
- **Private Connectivity**: No public IPs on service resources
- **VPC Isolation**: Separate networks per project
- **Firewall Rules**: Controlled traffic flow

### Application Security
- **Service Accounts**: Least privilege access
- **Secret Manager**: Encrypted credential storage
- **Cloud Armor** (Optional): Web Application Firewall
- **Rate Limiting**: Protection against abuse

### SSL/TLS
- **Managed SSL Certificates**: Automatic provisioning and renewal
- **HTTPS Enforcement**: HTTP traffic redirected to HTTPS
- **Modern TLS**: Secure encryption protocols

## Monitoring and Observability

### Load Balancer Project Monitoring
```bash
cd multi-project/lb-project
terraform output monitoring_urls
```

Access monitoring for:
- **Load Balancer Metrics**: Request latency, error rates
- **SSL Certificate Status**: Renewal status and health
- **PSC Connection Health**: Endpoint connectivity
- **Cloud Armor Logs** (if enabled): Security events

### Service Project Monitoring
```bash
cd multi-project/service-project
terraform output monitoring_urls
```

Monitor:
- **Cloud Run Metrics**: Instance counts, memory usage
- **Database Performance**: Connection counts, query performance
- **PSC Service Attachment**: Connection status

## Troubleshooting

### Common Issues

#### PSC Connection Problems
```bash
# Check PSC Service Attachment status
gcloud compute service-attachments describe [ATTACHMENT_NAME] --region=[REGION] --project=[SERVICE_PROJECT]

# Check PSC Endpoint status
gcloud compute forwarding-rules describe [ENDPOINT_NAME] --region=[REGION] --project=[LB_PROJECT]
```

#### SSL Certificate Issues
```bash
# Check certificate provisioning
gcloud compute ssl-certificates describe [CERT_NAME] --global --project=[LB_PROJECT]

# Common issue: DNS not pointing to load balancer IP
dig myapp.example.com
```

#### Cloud Run Connection Issues
```bash
# Check Cloud Run service status
gcloud run services describe [SERVICE_NAME] --region=[REGION] --project=[SERVICE_PROJECT]

# Check VPC Connector
gcloud compute networks vpc-access connectors describe [CONNECTOR_NAME] --region=[REGION] --project=[SERVICE_PROJECT]
```

### Health Check Failures
```bash
# Test health check path directly
curl http://[PSC_ENDPOINT_IP]/[HEALTH_CHECK_PATH]

# Check backend service health
gcloud compute backend-services get-health [BACKEND_SERVICE_NAME] --global --project=[LB_PROJECT]
```

## Cost Optimization

### Development Environment
- Set `min_instance_count = 0` for Cloud Run
- Use `db_tier = "db-f1-micro"` for database
- Disable CDN: `enable_cdn = false`
- Disable Cloud Armor: `enable_cloud_armor = false`

### Production Environment
- Use larger database tiers for performance
- Enable CDN for global performance
- Enable Cloud Armor for security
- Configure appropriate scaling limits

## Cleanup

```bash
# Clean up load balancer project first
cd multi-project/lb-project
terraform destroy

# Then clean up service project
cd multi-project/service-project
terraform destroy
```

## Advanced Configuration

### Custom Domain Routing
Configure multiple domains or path-based routing in the load balancer project:

```hcl
custom_routing_rules = [
  {
    hosts        = ["api.example.com"]
    path_matcher = "api-matcher"
    path_rules = [
      {
        paths = ["/v1/*", "/v2/*"]
      }
    ]
  }
]
```

### Multiple Service Projects
You can connect multiple service projects to the same load balancer by creating additional PSC endpoints and backend services.

### Cross-Region Deployment
Deploy service projects in multiple regions and configure global load balancing across regions for high availability.

## Next Steps

1. **CI/CD Integration**: Automate deployments with Cloud Build
2. **Monitoring Setup**: Configure alerting with Cloud Monitoring
3. **Backup Strategies**: Implement database backup policies
4. **Disaster Recovery**: Plan cross-region failover procedures
5. **Security Hardening**: Implement additional security policies