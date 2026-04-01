# Tiered Architecture for Scaling 600+ Cloud Run Services

This directory contains a complete implementation of a tiered load balancing architecture designed to overcome Google Cloud's hard limits and efficiently manage 600+ Cloud Run services across logical business domains.

## Problem Statement

Google Cloud's Global Load Balancer (GCLB) has hard limits that prevent direct scaling to 600 endpoints:

- **50 host rules** maximum per URL map
- **1 endpoint per PSC Network Endpoint Group** (NEG)  
- **50 backend services** practical limit per GCLB
- **100 route rules** across all path matchers

**Traditional approach fails**: 600 services → 600 backend services → Exceeds GCLB limits

## Solution: Tiered Architecture

Our tiered architecture federates multiple Internal ALBs via Private Service Connect (PSC), providing a scalable solution that can handle **2,500+ Cloud Run services**.

### Architecture Overview

```
Internet → [Tier 1: Global LB] → [PSC Endpoints] → [Tier 2: Internal ALBs] → [Cloud Run Services]
           (50 domains max)        (1 per domain)    (20-50 services each)    (600+ total)
```

### Scaling Mathematics
- **Tier 1**: 50 domains × 50 services per domain = **2,500 service capacity**
- **Your use case**: 600 services ÷ 40 services per domain = **15 domains needed**
- **Efficiency**: ~60% under capacity with room for growth

## Component Structure

### Tier 1: Global Load Balancer Federation (`tier1-gclb/`)
- **Purpose**: Internet-facing GCLB that federates multiple domains
- **Routing**: Host-based routing to domain-specific PSC endpoints
- **Features**: SSL termination, HTTP→HTTPS redirect, CDN, Cloud Armor
- **Scale**: Manages up to 50 domains (50 Internal ALBs)

### Tier 2: Internal ALB + Cloud Run (`tier2-internal-alb/`)
- **Purpose**: Domain-specific Internal ALB managing 20-50 Cloud Run services
- **Routing**: Path-based routing within each domain
- **Features**: Private networking, PSC service attachment, health checks
- **Scale**: 20-50 services per deployment

### Domain Service Examples (`domain-services/`)
- **Purpose**: Complete domain examples with real-world service distributions
- **Examples**: Payments (40 services), Orders, Identity, Catalog domains
- **Includes**: Service configurations, routing patterns, scaling strategies

## Quick Start Guide

### 1. Deploy Tier 2 (Domain Infrastructure)
For each domain (e.g., payments, orders, identity):

```bash
# Configure domain services
cd tier2-internal-alb/
cp ../domain-services/payments-domain/terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your configuration

# Deploy domain infrastructure
terraform init
terraform plan  
terraform apply

# Capture PSC Service Attachment URI for Tier 1
PSC_URI=$(terraform output -raw psc_service_attachment_uri)
echo "Domain PSC URI: $PSC_URI"
```

Repeat for each domain (15 domains for 600 services).

### 2. Deploy Tier 1 (Federation Layer) 
```bash
cd tier1-gclb/
cp terraform.tfvars.example terraform.tfvars

# Edit terraform.tfvars with:
# - All domain configurations 
# - PSC Service Attachment URIs from Tier 2 deployments
# - Your domain hostnames

terraform init
terraform plan
terraform apply

# Get load balancer IP for DNS
LB_IP=$(terraform output -raw load_balancer_ip) 
echo "Configure DNS: *.yourdomain.com → $LB_IP"
```

### 3. Configure DNS
Point all domain hostnames to the Tier 1 load balancer IP:
```bash
# DNS A Records
yourdomain.com           → [load_balancer_ip]
payments.yourdomain.com  → [load_balancer_ip]
orders.yourdomain.com    → [load_balancer_ip]
identity.yourdomain.com  → [load_balancer_ip]
# ... all other domain hostnames
```

### 4. Verify End-to-End Connectivity
```bash
# Test primary domain
curl -v https://yourdomain.com

# Test domain-specific routing  
curl -v https://payments.yourdomain.com/api/v1/payments/health
curl -v https://orders.yourdomain.com/api/v1/orders/health

# Verify SSL certificate
echo | openssl s_client -servername yourdomain.com -connect yourdomain.com:443
```

## Domain Distribution Strategy

### Example 600-Service Distribution

| Domain | Services | Hostnames | Example Services |
|--------|----------|-----------|------------------|
| payments | 40 | payments.*, billing.* | payment-api, stripe-connector, fraud-detection |
| orders | 45 | orders.*, inventory.* | order-api, fulfillment-service, shipping-tracker |
| identity | 35 | auth.*, users.* | auth-service, user-profiles, oauth-provider |
| catalog | 50 | catalog.*, search.* | product-api, search-service, recommendations |
| notifications | 30 | notifications.*, email.* | email-service, sms-gateway, push-notifications |
| analytics | 25 | analytics.*, reports.* | data-pipeline, report-generator, dashboards |
| support | 40 | support.*, help.* | ticket-system, chat-service, knowledge-base |
| content | 35 | content.*, media.* | cms-api, image-processor, cdn-manager |
| **Total** | **300** | | **8 domains configured** |

For 600 services, deploy **15 domains** with 35-45 services each.

## Service Organization Patterns

### Domain Boundaries
Each domain represents a **bounded context**:
- **payments**: All payment-related services and providers
- **orders**: Order lifecycle from cart to delivery  
- **identity**: Authentication, authorization, user management
- **catalog**: Product information, search, recommendations

### Service Distribution Within Domains
```
Domain Services (40 services example):
├── Core APIs (5)           # Main domain APIs
├── External Integrations (8) # Provider connectors
├── Processing Services (6)   # Background processing  
├── Security Services (5)     # Domain-specific security
├── Analytics Services (4)    # Domain analytics
├── Utility Services (4)      # Support and admin
└── Specialized Services (8)  # Domain-unique functions
```

### Routing Hierarchy
```
Tier 1: Host-based routing
├── payments.yourdomain.com → Payments Internal ALB
├── orders.yourdomain.com   → Orders Internal ALB  
└── identity.yourdomain.com → Identity Internal ALB

Tier 2: Path-based routing (within each domain)  
├── /api/v1/payments/*      → payment-api
├── /api/v1/process/*       → payment-processor
├── /webhooks/stripe/*      → stripe-connector
└── /api/v1/fraud/*         → fraud-detection
```

## Scaling Operations

### Adding New Services (Within Domain Limits)
1. **Update Tier 2 configuration** with new services
2. **Add routing rules** for new service paths  
3. **Deploy updated configuration**: `terraform apply`
4. **Verify routing** and health checks

### Adding New Domains (Expanding Beyond 50 Services)
1. **Create new domain deployment** from Tier 2 template
2. **Deploy domain infrastructure** and capture PSC URI
3. **Update Tier 1 configuration** with new domain
4. **Deploy federation updates**: `terraform apply`
5. **Configure DNS** for new domain hostnames

### Cross-Domain Service Migration
When restructuring service boundaries:
1. **Deploy service in new domain** (Tier 2)
2. **Update routing** to include both domains temporarily
3. **Migrate traffic** gradually using weighted routing
4. **Remove old service** once migration complete

## Performance Characteristics

### Latency Analysis
- **Tier 1 → Tier 2**: +2-5ms PSC overhead
- **Tier 2 → Cloud Run**: +1-3ms Internal ALB overhead
- **Total overhead**: ~5-10ms vs direct GCLB connection
- **Benefit**: Scales beyond single GCLB limits

### Throughput Capacity
- **Single GCLB**: ~1M requests/second theoretical
- **Tiered architecture**: 50 Internal ALBs × 100K RPS = **5M RPS capacity**
- **Bottleneck**: Usually at Cloud Run service level, not load balancers

### Regional Considerations
- **Deploy Tier 2** in same region as Cloud Run services
- **Tier 1 GCLB** routes to nearest healthy region automatically
- **PSC connectivity** is regional (no cross-region PSC)

## Cost Analysis

### Infrastructure Costs (Monthly estimates)
- **Tier 1 GCLB**: $18 base + $0.008/GB traffic processing
- **Tier 2 Internal ALBs**: 15 ALBs × $18 = $270/month
- **Health Checks**: 15 domains × $0.50 = $7.50/month  
- **PSC Attachments**: $0/month (no additional cost)
- **SSL Certificates**: $0/month (Google-managed)
- **Total base cost**: ~$295/month for load balancing infrastructure

### Traffic Costs 
- **GCLB processing**: $0.008-$0.016 per GB
- **Internal ALB processing**: $0.008 per GB  
- **PSC data transfer**: $0.01 per GB (cross-project)
- **Cloud Run requests**: Variable by service usage

### Cost vs Single GCLB
- **Single GCLB**: $18/month (impossible for 600 services)
- **Tiered architecture**: $295/month (supports 2,500+ services)
- **Cost per service**: $0.49/month/service for load balancing
- **Scaling efficiency**: Dramatically better cost per service at scale

## Monitoring and Operations

### Load Balancer Metrics
Monitor via Cloud Monitoring:
- **Request rates** per domain and service
- **Latency percentiles** (P50, P95, P99) 
- **Error rates** (4xx, 5xx) by domain
- **Backend health** across all tiers
- **PSC connection status** and bandwidth

### Health Check Strategy
- **Tier 1**: PSC endpoint health (connects to Tier 2)
- **Tier 2**: Individual service health checks  
- **Services**: Application-level health endpoints

### Logging and Tracing
```bash
# Tier 1 access logs
gcloud logging read "resource.type=http_load_balancer" --project=tier1-project

# Tier 2 access logs  
gcloud logging read "resource.type=internal_http_load_balancer" --project=domain-project

# Distributed tracing across tiers
# Use Cloud Trace for end-to-end request tracing
```

## Security Architecture

### Network Security
- **Internet → Tier 1**: HTTPS only, Cloud Armor protection
- **Tier 1 → Tier 2**: Private Service Connect (no internet routing)
- **Tier 2 → Services**: Private VPC networking via VPC Connector
- **Service → Service**: Internal service mesh with Istio (optional)

### Identity and Access
- **Project separation**: Tier 1, Tier 2, and services in separate projects
- **Minimal IAM**: Each component has minimum required permissions
- **Service accounts**: Dedicated per tier with Workload Identity
- **API security**: OAuth 2.0/JWT for service-to-service communication

### Compliance Features
- **PCI DSS**: Payment domain isolated, dedicated security services
- **SOX**: Audit logging, access controls, change management
- **GDPR**: Data residency controls, encryption, access logging
- **HIPAA**: PHI handling in dedicated domains with enhanced security

## Troubleshooting Guide  

### Common Issues and Solutions

#### 1. PSC Connection Failures
```bash
# Check PSC Service Attachment status
gcloud compute service-attachments describe [attachment] --region=[region] 

# Verify producer accept list
gcloud compute service-attachments describe [attachment] --region=[region] \
  --format="value(producerAcceptList)"

# Check connection approval  
gcloud compute service-attachments get-connection-details [attachment] --region=[region]
```

#### 2. SSL Certificate Provisioning Delays
```bash
# Check certificate status (can take 10-60 minutes)
gcloud compute ssl-certificates describe [cert-name] --global \
  --format="value(managed.status,managed.domains)"

# Verify DNS propagation
dig yourdomain.com
nslookup payments.yourdomain.com
```

#### 3. Health Check Failures
```bash
# Check backend service health
gcloud compute backend-services get-health [backend-name] --global

# Test service endpoint directly  
curl -H "Host: payments.yourdomain.com" http://[internal-alb-ip]/health
```

#### 4. Routing Issues
```bash
# Verify URL map configuration
gcloud compute url-maps describe [url-map] --global

# Check host rule and path matcher configuration
gcloud compute url-maps describe [url-map] --global \
  --format="value(hostRules,pathMatchers)"
```

### Performance Debugging
```bash
# Check load balancer latency
gcloud monitoring metrics list --filter="metric.type:loadbalancing"

# Analyze traffic distribution
gcloud logging read "resource.type=http_load_balancer" \
  --format="csv(httpRequest.requestUrl,httpRequest.status)" 

# Monitor Cloud Run cold starts
gcloud monitoring metrics list --filter="metric.type:run.googleapis.com/container/billable_instance_time"
```

## Advanced Scenarios

### Multi-Region Deployment
Deploy tiered architecture across regions for global coverage:

```
Production Deployment:
├── US: us-central1 (Tier 1) → us-central1 domains (Tier 2)
├── EU: europe-west1 (Tier 1) → europe-west1 domains (Tier 2)  
└── APAC: asia-southeast1 (Tier 1) → asia-southeast1 domains (Tier 2)

DNS Routing:
├── US users → us-central1 GCLB
├── EU users → europe-west1 GCLB
└── APAC users → asia-southeast1 GCLB
```

### Disaster Recovery
- **Health-based failover**: Unhealthy PSC endpoints automatically removed
- **Cross-region failover**: DNS-based routing to backup regions
- **Service-level failover**: Multiple Cloud Run services per endpoint

### Hybrid Cloud Integration
- **On-premises services**: Use PSC to connect to on-prem NEGs
- **Multi-cloud**: Route selected domains to other cloud providers
- **Migration patterns**: Gradually move services between environments

## Next Steps  

1. **Review domain examples** in `domain-services/` directory
2. **Plan your domain boundaries** based on your service architecture
3. **Start with pilot domain** (deploy Tier 2 for one domain)
4. **Verify connectivity** before scaling to all domains
5. **Monitor performance** and adjust configurations as needed

This tiered architecture provides a production-ready solution for scaling Cloud Run services beyond Google Cloud's single load balancer limits while maintaining performance, security, and cost efficiency.