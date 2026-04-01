# Domain Service Examples

This directory contains concrete examples of how to organize and configure Cloud Run services within specific domains for the tiered architecture. Each example demonstrates a complete domain with 20-50 services organized by business function.

## Domain Organization Strategy

Each domain represents a bounded context in your application architecture:

- **payments**: Payment processing, billing, invoicing, fraud detection
- **orders**: Order management, inventory, fulfillment, shipping  
- **identity**: Authentication, authorization, user management
- **catalog**: Product catalog, search, recommendations, reviews
- **notifications**: Email, SMS, push notifications, webhooks
- **analytics**: Data processing, reporting, metrics, dashboards
- **support**: Customer support, ticketing, knowledge base
- **content**: Content management, media processing, asset delivery

## Service Scaling Guidelines

### Optimal Service Distribution
- **20-30 services**: Optimal for Internal ALB performance
- **31-40 services**: Good performance with proper resource allocation
- **41-50 services**: Maximum recommended before domain splitting
- **50+ services**: Consider domain subdivision (e.g., payments-processing, payments-billing)

### Service Types Within Domains
1. **Core APIs**: Primary domain services (payment-api, order-api)
2. **Processing Services**: Background processing (payment-processor, order-fulfillment)
3. **Integration Services**: External API connectors (stripe-connector, ups-integration)
4. **Utility Services**: Domain-specific utilities (fraud-detection, inventory-tracker)
5. **Analytics Services**: Domain metrics and reporting (payment-analytics, order-insights)

## Path-Based Routing Patterns

### RESTful API Patterns
```
/api/v1/{resource}/*          → {resource}-api
/api/v1/{resource}/process/*  → {resource}-processor  
/api/v1/{resource}/admin/*    → {resource}-admin
/webhooks/{provider}/*        → {provider}-webhook-handler
/health                       → health-check-service
```

### Service-Specific Patterns
```
# Payments Domain
/api/v1/payments/*           → payment-api
/api/v1/payments/process/*   → payment-processor
/api/v1/billing/*            → billing-service
/api/v1/invoices/*           → invoice-service
/api/v1/subscriptions/*      → subscription-manager
/webhooks/stripe/*           → stripe-webhook-handler

# Orders Domain
/api/v1/orders/*            → order-api
/api/v1/inventory/*         → inventory-service
/api/v1/fulfillment/*       → fulfillment-service
/api/v1/shipping/*          → shipping-service
/api/v1/returns/*           → returns-processor
```

## Environment Configuration

### Service Environment Variables
Each service should have environment-specific configuration:

```hcl
env_vars = {
  # Database connections
  DB_CONNECTION_NAME = "project:region:instance"
  DB_NAME           = "service_db"
  
  # External service configurations  
  STRIPE_API_KEY    = "sk_live_***"
  SENDGRID_API_KEY  = "SG.***"
  
  # Service-specific settings
  MAX_RETRY_ATTEMPTS = "3"
  TIMEOUT_SECONDS   = "30"
  
  # Environment markers
  ENV               = "production"
  LOG_LEVEL        = "INFO"
}
```

### Resource Sizing Guidelines
- **Light services** (health checks, simple APIs): 256Mi RAM, 0.5 CPU
- **Standard services** (CRUD APIs, processors): 512Mi RAM, 1 CPU  
- **Heavy services** (analytics, ML, media processing): 1-2Gi RAM, 2-4 CPU
- **Background services** (batch processors): Variable based on workload

## Example Implementations

The subdirectories contain complete domain examples:

- `payments-domain/`: Complete payments ecosystem (40 services)
- `orders-domain/`: Order management system (35 services)  
- `identity-domain/`: Authentication and user services (25 services)

Each example includes:
- Complete `terraform.tfvars` with all services defined
- Path-based routing configuration  
- Environment variable templates
- Resource sizing recommendations
- Deployment and testing scripts

## Best Practices

### Service Organization
1. **Group related functionality** in the same domain
2. **Keep services focused** on single responsibilities
3. **Use consistent naming** conventions across domains
4. **Plan for growth** but avoid premature optimization

### Configuration Management
1. **Use environment-specific** variable files
2. **Externalize secrets** to Secret Manager
3. **Template common patterns** for consistency
4. **Version control** all configurations

### Deployment Strategy
1. **Deploy domains independently** for faster iterations
2. **Use staged rollouts** for critical services
3. **Maintain backward compatibility** during updates
4. **Monitor resource usage** and adjust sizing

### Monitoring and Observability
1. **Implement health checks** for all services
2. **Use structured logging** with consistent formats
3. **Define SLIs/SLOs** per domain
4. **Set up alerting** for critical service failures

## Scaling Patterns

### Horizontal Scaling (More Services)
When a domain reaches service limits:
```
payments-domain (50 services)
├── payments-core-domain (25 services)    # Core payment APIs
└── payments-billing-domain (25 services) # Billing and invoicing
```

### Vertical Scaling (Larger Services)
For high-traffic services:
```hcl
payment-api = {
  memory        = "2Gi"
  cpu           = "4"
  min_instances = 5   # Always-on for low latency
  max_instances = 200 # High peak capacity
}
```

### Geographic Scaling (Multi-Region)
Deploy domains in multiple regions:
```
us-central1-payments    # US traffic
europe-west1-payments   # EU traffic  
asia-southeast1-payments # APAC traffic
```

This approach allows you to efficiently organize and scale your 600+ Cloud Run services across logical business domains while maintaining performance and operational simplicity.