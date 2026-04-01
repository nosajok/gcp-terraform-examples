# Tier 2: Internal ALB + Cloud Run Services

This component implements the second tier of our scalable load balancing architecture. Each Tier 2 deployment manages 20-50 Cloud Run services within a single domain (e.g., payments, orders, identity) using an Internal Application Load Balancer with Private Service Connect (PSC) connectivity.

## Architecture Overview

```
[Tier 1 GCLB] → [PSC Endpoint] → [PSC Service Attachment] → [Internal ALB] → [Cloud Run Services]
```

### Key Components

1. **Internal Application Load Balancer (ALB)**
   - Regional load balancer for high performance
   - Path-based routing to individual services
   - Health checks for service monitoring
   - Supports 20-50 backend services efficiently

2. **Cloud Run Services**
   - Serverless container services
   - Auto-scaling based on demand (0 to 100+ instances)
   - Private networking via VPC Connector
   - Service-specific configuration (memory, CPU, environment)

3. **Private Service Connect (PSC) Service Attachment**
   - Exposes Internal ALB to Tier 1 GLCBs
   - Cross-project connectivity without VPC peering
   - Connection approval controls
   - Bandwidth and connection limits

4. **Network Endpoint Groups (NEGs)**
   - Serverless NEGs for Cloud Run integration
   - Regional distribution for high availability
   - Automatic endpoint management

## Domain-Based Organization

Each Tier 2 deployment represents a logical domain:

- **payments**: Payment processing, billing, invoicing, fraud detection
- **orders**: Order management, inventory, fulfillment, shipping
- **identity**: Authentication, authorization, user management, profiles
- **catalog**: Product catalog, search, recommendations, reviews
- **notifications**: Email, SMS, push notifications, webhooks

## Service Scaling Pattern

### Recommended Service Distribution
- **20-50 services per domain** (optimal for Internal ALB performance)
- **Main service**: Primary domain API (e.g., payment-api)
- **Processing services**: Background processing (e.g., payment-processor)
- **Specialized services**: Domain-specific functions (fraud-detection, analytics)
- **Integration services**: Webhooks, external API connectors

### Path-Based Routing Example
```
/api/v1/payments/*     → payment-api
/api/v1/process/*      → payment-processor
/api/v1/verify/*       → payment-verification
/api/v1/billing/*      → billing-service
/api/v1/subscriptions/* → subscription-manager
/webhooks/*            → payment-webhooks
```

## Configuration

### 1. Copy and Configure Variables
```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your configuration
```

### 2. Update Service Configuration
Configure your services in the `services` map:
```hcl
services = {
  service-name = {
    image         = "gcr.io/project/image:tag"
    memory        = "512Mi"
    cpu           = "1"
    min_instances = 0
    max_instances = 100
    env_vars = {
      ENV_VAR = "value"
    }
  }
}
```

### 3. Configure Routing
Set up host rules and path matchers:
```hcl
host_rules = [
  {
    hosts        = ["domain.yourdomain.com"]
    path_matcher = "domain-paths"
  }
]

path_matchers = [
  {
    name            = "domain-paths"
    default_service = "main-service"
    path_rules = [
      {
        paths   = ["/api/v1/specific/*"]
        service = "specific-service"
      }
    ]
  }
]
```

## Deployment

### Prerequisites
- Google Cloud Project with required APIs enabled
- Terraform >= 1.0 installed
- Appropriate IAM permissions

### Deploy
```bash
# Initialize Terraform
terraform init

# Plan deployment
terraform plan

# Apply configuration
terraform apply
```

### Verify Deployment
```bash
# Check PSC Service Attachment
gcloud compute service-attachments describe [attachment-name] \
    --region=[region] \
    --project=[project-id]

# Check Cloud Run services
gcloud run services list --project=[project-id]

# Check Internal ALB
gcloud compute forwarding-rules describe [alb-name] \
    --region=[region] \
    --project=[project-id]
```

## Outputs

Key outputs for Tier 1 integration:

- `psc_service_attachment_uri`: URI for Tier 1 PSC Endpoint connection
- `internal_alb_ip`: Internal ALB IP address
- `cloud_run_services`: Map of service names to URLs
- `routing_summary`: Overview of routing configuration

## Scaling Considerations

### Service Distribution
- **Optimal**: 20-30 services per domain
- **Maximum recommended**: 50 services per domain
- **Beyond 50**: Create additional Tier 2 deployments (e.g., payments-v2)

### Traffic Patterns
- **High-frequency services**: Set `min_instances > 0` to reduce cold starts
- **Batch services**: Use `min_instances = 0` for cost optimization
- **Critical services**: Increase `max_instances` for peak capacity

### Resource Limits
- **Internal ALB**: 50 backend services per load balancer
- **PSC Service Attachment**: 10 consumer connections (configurable)
- **Cloud Run**: 1000 instances per service maximum

## Monitoring and Troubleshooting

### Health Checks
- Automatic health checks for all backend services
- Configurable health check paths and intervals
- Unhealthy backend removal

### Logging
- Cloud Run service logs in Cloud Logging
- Load balancer access logs
- PSC connection logs

### Metrics
- Service request counts and latencies
- Load balancer metrics
- PSC connection status

## Security

### Network Security
- Private networking via VPC Connector
- No direct internet access to services
- PSC provides secure cross-project connectivity

### IAM
- Dedicated service account per domain
- Minimal required permissions
- Workload Identity integration

### Access Control
- PSC producer accept list
- Connection approval workflow
- Project-level isolation

## Cost Optimization

### Resource Sizing
- Right-size CPU and memory based on workload
- Use fractional CPUs (0.5, 1.5) where appropriate
- Monitor and adjust min/max instances

### Traffic Distribution
- Use Internal ALB for efficient regional routing
- Minimize cross-region traffic
- Leverage Cloud Run's pay-per-request model

## Integration with Tier 1

This Tier 2 component exposes a PSC Service Attachment that Tier 1 GLCBs connect to via PSC Endpoints. The PSC architecture provides:

- **Cross-project connectivity** without complex VPC peering
- **Scalable connection management** (multiple Tier 1 projects can connect)
- **Bandwidth control** and connection limits
- **Simplified networking** with automatic routing

See `../tier1-gclb/README.md` for Tier 1 configuration details.