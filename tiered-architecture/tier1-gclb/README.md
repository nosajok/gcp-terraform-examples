# Tier 1: Global Load Balancer Federation

This component implements the top tier of our scalable load balancing architecture. The Tier 1 Global Load Balancer (GCLB) federates multiple Tier 2 Internal ALBs via Private Service Connect (PSC) endpoints, enabling you to scale beyond Google Cloud's single load balancer limits.

## Architecture Overview

```
Internet → [Tier 1 GCLB] → [PSC Endpoints] → [Tier 2 Internal ALBs] → [Cloud Run Services]
```

### Scaling Capacity

- **Single GCLB limits**: 50 host rules, 1 endpoint per PSC NEG
- **Tier 1 architecture**: 50 domains × 50 services per domain = **2,500 Cloud Run services**
- **Your use case**: 600 services ÷ 40 services per domain = **15 domains needed**

## Key Components

### 1. External Global Load Balancer (GCLB)
- **Internet-facing** entry point for all traffic
- **Host-based routing** to appropriate domain endpoints
- **SSL termination** with managed certificates
- **HTTP to HTTPS redirect** for security
- **Global anycast IP** for performance

### 2. PSC Network Endpoint Groups (NEGs)
- **One PSC NEG per domain** (payments, orders, identity, etc.)
- **Single endpoint per NEG** connecting to Tier 2 Internal ALB
- **Cross-project connectivity** without VPC peering
- **Automatic endpoint management**

### 3. Backend Services
- **One backend service per domain** routing to PSC endpoint
- **Health checks** for PSC endpoint monitoring
- **Cloud CDN integration** for static content caching
- **Cloud Armor integration** for security policies

### 4. Security Features
- **Cloud Armor security policies** with DDoS protection
- **Rate limiting** (configurable per minute)
- **SSL policies** for encryption standards
- **IP allowlisting/blocklisting** capabilities

## Domain-Based Federation

Each PSC endpoint represents a complete domain with 20-50 services:

### Example Domain Distribution (600 services)
```
Domain          Services    Hostname Examples
payments        40 services → payments.yourdomain.com, billing.yourdomain.com
orders          45 services → orders.yourdomain.com, inventory.yourdomain.com
identity        35 services → auth.yourdomain.com, users.yourdomain.com
catalog         50 services → catalog.yourdomain.com, search.yourdomain.com
notifications   30 services → notifications.yourdomain.com, email.yourdomain.com
analytics       25 services → analytics.yourdomain.com, reports.yourdomain.com
support         40 services → support.yourdomain.com, help.yourdomain.com
content         35 services → content.yourdomain.com, media.yourdomain.com
...
Total: 600 services across 15 domains
```

## Configuration

### 1. Copy and Configure Variables
```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your configuration
```

### 2. Configure Domain Mappings
For each Tier 2 deployment, add a domain configuration:
```hcl
domain_configs = [
  {
    domain    = "payments"
    hostnames = ["payments.yourdomain.com", "billing.yourdomain.com"]
    # Get this URI from Tier 2 deployment output
    psc_service_attachment_uri = "projects/payments-project/regions/us-central1/serviceAttachments/payments-psc-attachment"
    region     = "us-central1"
    project_id = "payments-project"
  },
  # ... more domains
]
```

### 3. SSL Certificate Configuration
The managed SSL certificate automatically includes:
- Primary domain: `yourdomain.com`
- All hostnames from domain configurations
- Automatic renewal and management

### 4. Security Policy Configuration
```hcl
enable_cloud_armor    = true
rate_limit_threshold  = 2000  # requests per minute
```

## Deployment Workflow

### Prerequisites
1. **Deploy Tier 2 components first** (one per domain)
2. **Collect PSC Service Attachment URIs** from Tier 2 outputs
3. **Configure DNS** (after Tier 1 deployment)

### Deploy Tier 1
```bash
# Initialize Terraform
terraform init

# Plan deployment
terraform plan

# Apply configuration
terraform apply
```

### Post-Deployment DNS Setup
Use the output `dns_records` to configure your DNS:
```bash
# Get the load balancer IP
terraform output load_balancer_ip

# Configure DNS A records
yourdomain.com          → [load_balancer_ip]
payments.yourdomain.com → [load_balancer_ip]
orders.yourdomain.com   → [load_balancer_ip]
# ... etc
```

## Monitoring and Management

### Load Balancer Metrics
- **Request rate** and **latency** per backend service
- **Error rates** (4xx, 5xx) by domain
- **PSC endpoint health** status
- **SSL certificate** provisioning status

### Access Logs
```bash
# View access logs in Cloud Logging
gcloud logging read "resource.type=http_load_balancer" \
    --project=your-tier1-project \
    --limit=100
```

### Health Monitoring
```bash
# Check backend service health
gcloud compute backend-services get-health payments-backend \
    --global \
    --project=your-tier1-project
```

## Scaling Operations

### Adding New Domains
1. **Deploy new Tier 2** Internal ALB for the domain
2. **Update Tier 1 configuration** with new domain config
3. **Apply Terraform changes**: `terraform apply`
4. **Update DNS records** for new hostnames

### Domain Redistribution
When a domain exceeds 50 services:
1. **Split domain** (e.g., payments → payments-v1, payments-v2)
2. **Deploy additional Tier 2** for new domain split
3. **Update routing** in Tier 1 configuration
4. **Migrate traffic** gradually between old and new domains

## Performance Optimization

### Regional Distribution
- **Deploy Tier 2** in multiple regions for global coverage
- **Use regional PSC attachments** for lower latency
- **Configure GCLB** to route to nearest healthy region

### Caching Strategy
- **Cloud CDN** enabled for static content
- **Cache policies** configured per domain
- **Custom cache keys** for dynamic content

### Connection Limits
- **PSC attachment limits**: 10 connections per attachment (configurable)
- **Backend service limits**: 50 backend services per GCLB
- **Host rule limits**: 50 host rules per URL map

## Security Best Practices

### Network Security
- **Private Service Connect** provides network isolation
- **No direct internet access** to backend services
- **Cross-project boundaries** maintained via PSC

### Identity and Access
- **Separate projects** for Tier 1 and Tier 2 components
- **Minimal IAM permissions** per project
- **Service account isolation** between tiers

### Application Security
- **Cloud Armor** protection against DDoS
- **Rate limiting** per client IP
- **SSL/TLS encryption** for all traffic

## Cost Analysis

### Resource Costs (Monthly estimates for 600 services)
- **Global Load Balancer**: ~$18/month base + $0.008/traffic
- **Backend Services**: 15 domains × $0/month (no additional cost)
- **Health Checks**: 15 checks × $0.50 = $7.50/month
- **PSC Endpoints**: 15 endpoints × $0/month (no additional cost)
- **SSL Certificate**: $0/month (Google-managed)
- **Cloud CDN**: Variable based on cache hit ratio

### Traffic Costs
- **GCLB data processing**: $0.008-$0.016 per GB
- **PSC data transfer**: $0.01 per GB (inter-project)
- **Cloud Run requests**: Tier 2 billing

## Troubleshooting

### Common Issues

1. **SSL Certificate Provisioning**
   ```bash
   # Check certificate status
   gcloud compute ssl-certificates describe [cert-name] --global
   ```

2. **PSC Connection Issues**
   ```bash
   # Verify PSC endpoint health
   gcloud compute network-endpoint-groups list --global
   ```

3. **Backend Service Health**
   ```bash
   # Check backend health status
   gcloud compute backend-services get-health [backend-name] --global
   ```

### Load Balancer Testing
```bash
# Test primary domain
curl -v https://yourdomain.com

# Test domain-specific routing
curl -v https://payments.yourdomain.com/api/v1/payments/health
curl -v https://orders.yourdomain.com/api/v1/orders/health

# Test SSL certificate
openssl s_client -servername yourdomain.com -connect yourdomain.com:443
```

## Integration with Tier 2

This component depends on Tier 2 Internal ALBs being deployed first:

1. **Deploy Tier 2** components for each domain
2. **Collect PSC Service Attachment URIs** from Tier 2 outputs:
   ```bash
   cd ../tier2-internal-alb
   terraform output psc_service_attachment_uri
   ```
3. **Configure domain_configs** in Tier 1 with collected URIs
4. **Deploy Tier 1** with complete domain configuration

## Advanced Scenarios

### Multi-Region Deployment
Deploy Tier 1 GLCBs in multiple regions for global coverage:
- **US**: us-central1 GCLB → US-based Tier 2 deployments
- **Europe**: europe-west1 GCLB → EU-based Tier 2 deployments
- **Asia**: asia-southeast1 GCLB → Asia-based Tier 2 deployments

### Disaster Recovery
- **Health check failures** automatically remove unhealthy PSC endpoints
- **Multi-region Tier 2** deployments provide failover capabilities
- **DNS failover** can redirect traffic to backup GLCBs

This Tier 1 component completes the tiered architecture, providing a scalable solution for managing 600+ Cloud Run services across logical domain boundaries.