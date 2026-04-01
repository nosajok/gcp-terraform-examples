# Payments Domain - Complete Example

This directory contains a comprehensive example of a payments domain with 40 Cloud Run services, demonstrating how to organize a complex payment ecosystem within the tiered architecture.

## Domain Overview: Payments Ecosystem (40 Services)

This payments domain handles the complete payment lifecycle from initial transaction through billing, refunds, and analytics. It demonstrates real-world complexity with multiple payment providers, fraud detection, subscription billing, and comprehensive reporting.

### Service Categories

#### 1. Core Payment APIs (5 services)
- **payment-api**: Main payment processing API
- **payment-processor**: Background payment processing
- **payment-gateway**: Payment gateway integration layer
- **payment-validation**: Payment data validation
- **payment-authorization**: Payment authorization logic

#### 2. Payment Provider Integrations (8 services)
- **stripe-connector**: Stripe payment integration
- **paypal-connector**: PayPal payment integration  
- **square-connector**: Square payment integration
- **adyen-connector**: Adyen payment integration
- **braintree-connector**: Braintree integration
- **worldpay-connector**: Worldpay integration
- **authorize-net-connector**: Authorize.Net integration
- **apple-pay-connector**: Apple Pay integration

#### 3. Billing and Subscriptions (6 services)
- **billing-service**: Main billing operations
- **subscription-manager**: Subscription lifecycle management
- **invoice-service**: Invoice generation and delivery
- **recurring-billing**: Automated recurring payments
- **dunning-management**: Failed payment handling
- **tax-calculation**: Tax computation and compliance

#### 4. Refunds and Disputes (4 services)
- **refund-processor**: Refund processing and management
- **chargeback-manager**: Chargeback handling
- **dispute-resolution**: Payment dispute resolution
- **refund-analytics**: Refund trend analysis

#### 5. Fraud Detection and Security (5 services)
- **fraud-detection**: ML-based fraud detection
- **risk-assessment**: Transaction risk scoring
- **velocity-checking**: Transaction velocity monitoring
- **device-fingerprinting**: Device identification
- **pci-compliance**: PCI DSS compliance monitoring

#### 6. Analytics and Reporting (4 services)
- **payment-analytics**: Payment data analytics
- **revenue-tracking**: Revenue recognition and tracking
- **financial-reporting**: Financial report generation
- **merchant-dashboard**: Merchant-facing dashboard

#### 7. Webhooks and Integration (4 services)
- **webhook-service**: Webhook delivery management
- **event-publisher**: Event streaming and publishing
- **api-gateway-internal**: Internal API gateway
- **sync-service**: External system synchronization

#### 8. Support and Administration (4 services)
- **payment-support**: Customer support tools
- **transaction-lookup**: Transaction search and lookup
- **audit-service**: Audit logging and compliance
- **health-monitor**: Service health monitoring

## Routing Architecture

### Host-Based Routing
```
payments.yourdomain.com  → Payment APIs, processing, providers
billing.yourdomain.com   → Billing, subscriptions, invoices
invoices.yourdomain.com  → Invoice-specific operations
```

### Path-Based Routing Examples
```
# Core Operations
/api/v1/payments/*        → payment-api
/api/v1/payments/process* → payment-processor
/api/v1/gateway/*         → payment-gateway

# Provider Webhooks  
/webhooks/stripe/*        → stripe-connector
/webhooks/paypal/*        → paypal-connector
/webhooks/square/*        → square-connector

# Billing Operations
/api/v1/billing/*         → billing-service
/api/v1/subscriptions/*   → subscription-manager
/api/v1/invoices/*        → invoice-service

# Security and Compliance
/api/v1/fraud/*           → fraud-detection
/api/v1/risk/*            → risk-assessment

# Analytics and Support
/api/v1/analytics/*       → payment-analytics
/api/v1/support/*         → payment-support
/health                   → health-monitor
```

## Service Scaling Configuration

### Always-On Services (min_instances > 0)
High-traffic services that require immediate response:
- **payment-api**: 3 minimum instances (core API)
- **payment-processor**: 2 minimum instances (processing queue)
- **stripe-connector**: 1 minimum instance (primary provider)
- **billing-service**: 1 minimum instance (billing operations)
- **fraud-detection**: 1 minimum instance (real-time fraud checks)
- **pci-compliance**: 1 minimum instance (security monitoring)
- **api-gateway-internal**: 1 minimum instance (internal routing)
- **audit-service**: 1 minimum instance (compliance logging)  
- **health-monitor**: 1 minimum instance (monitoring)

### Scale-to-Zero Services (min_instances = 0)
Services that can handle cold starts for cost optimization:
- Secondary payment providers (PayPal, Square, etc.)
- Analytics and reporting services
- Administrative and support services  
- Webhook handlers for low-volume providers

### High-Capacity Services
Services configured for peak traffic:
- **payment-api**: Up to 150 instances
- **payment-processor**: Up to 100 instances
- **webhook-service**: Up to 50 instances (webhook bursts)

## Resource Sizing Strategy

### Heavy Services (1-2Gi RAM, 2-4 CPU)
- **payment-api**: High throughput, complex processing
- **payment-processor**: Batch processing, queue management
- **fraud-detection**: ML inference, real-time analysis
- **payment-analytics**: Data processing, aggregation

### Medium Services (512Mi RAM, 1 CPU)
- **billing-service**: Moderate complexity, database operations
- **subscription-manager**: Subscription lifecycle logic
- **invoice-service**: Document generation, email delivery
- Provider connectors with complex APIs

### Light Services (256Mi RAM, 0.5 CPU)
- **health-monitor**: Simple health checks
- **webhook-service**: HTTP request forwarding
- Simple provider connectors
- Administrative services

## Environment Configuration

### Database Connections
Each service connects to domain-specific databases:
```hcl
env_vars = {
  DB_CONNECTION_NAME = "payments-project:us-central1:payments-db"
  DB_NAME           = "payments_production"
  DB_POOL_SIZE      = "10"
}
```

### External Service Credentials
Secure credential management for payment providers:
```hcl
env_vars = {
  STRIPE_API_KEY    = "sk_live_***"  # From Secret Manager
  STRIPE_WEBHOOK_SECRET = "whsec_***"
  PAYPAL_CLIENT_ID  = "paypal_***"
  PAYPAL_CLIENT_SECRET = "paypal_secret_***"
}
```

### Service-Specific Configuration 
Each service has tailored configuration:
```hcl
# Fraud Detection
env_vars = {
  ML_MODEL_VERSION = "v2.1"
  FRAUD_THRESHOLD  = "0.85"
  REVIEW_THRESHOLD = "0.60"
}

# Subscription Manager  
env_vars = {
  SUBSCRIPTION_CHECK_INTERVAL = "24h"
  DUNNING_MANAGEMENT = "enabled"
  TRIAL_PERIOD_DAYS = "14"
}
```

## Deployment Instructions

### 1. Prerequisites
- Deploy Tier 2 Internal ALB infrastructure
- Set up payment provider accounts (Stripe, PayPal, etc.)
- Configure database instances
- Set up Secret Manager with API keys

### 2. Configuration
```bash
# Copy the example configuration
cp terraform.tfvars.example ../../../tier2-internal-alb/terraform.tfvars

# Update with your specific values:
# - project_id: Your payments project ID  
# - Container image URIs for each service
# - Payment provider API keys (use Secret Manager)
# - Database connection strings
# - Domain hostnames
```

### 3. Deploy Infrastructure
```bash
cd ../../../tier2-internal-alb
terraform init
terraform plan
terraform apply
```

### 4. Verify Deployment
```bash
# Check PSC Service Attachment (needed for Tier 1)
terraform output psc_service_attachment_uri

# Test core payment endpoint
curl -H "Authorization: Bearer $TOKEN" \
     https://payments.yourdomain.com/api/v1/payments/health

# Test provider webhooks
curl -X POST https://payments.yourdomain.com/webhooks/stripe/test
```

## Monitoring and Operations

### Health Checks
All services implement `/health` endpoints:
- **payment-api**: Database connectivity, provider status
- **fraud-detection**: ML model health, queue status
- **billing-service**: Database, tax service connectivity
- **webhook-service**: Queue health, delivery status

### Key Metrics to Monitor
- **Payment success rate**: Target >99.5%
- **Fraud detection accuracy**: Monitor false positives/negatives
- **Provider response times**: Alert on >2s latency
- **Webhook delivery rate**: Target >99% successful delivery
- **Subscription renewal rate**: Monitor billing failures
- **Refund processing time**: Target <24 hours

### Alerting Configuration
```yaml
# Example Cloud Monitoring alerts
payment_failures:
  condition: payment_success_rate < 95%
  duration: 5 minutes
  
fraud_detection_latency:
  condition: fraud_detection_p99_latency > 1000ms  
  duration: 2 minutes
  
webhook_failures:
  condition: webhook_delivery_rate < 90%
  duration: 10 minutes
```

### Log Aggregation
Structured logging with consistent formats:
```json
{
  "timestamp": "2024-01-15T10:30:00Z",
  "service": "payment-api",
  "transaction_id": "txn_1234567890",
  "user_id": "usr_abcdef",
  "amount": 99.99,
  "currency": "USD",
  "provider": "stripe",
  "status": "completed",
  "processing_time_ms": 1250
}
```

## Security Considerations

### PCI DSS Compliance
- **pci-compliance** service monitors all requirements
- Encrypted data storage and transmission
- Regular security scans and audits
- Access logging and monitoring

### API Security
- OAuth 2.0 / JWT authentication required
- Rate limiting per API key
- IP allowlisting for admin operations
- Webhook signature verification

### Data Protection
- No sensitive card data stored in logs
- PII encryption at rest and in transit
- Audit trail for all payment operations
- Geographic data residency compliance

## Cost Optimization

### Instance Sizing
- **Total minimum instances**: 11 (always-on services)
- **Peak capacity**: ~900 instances across all services
- **Estimated base cost**: $150-200/month for minimum instances
- **Variable cost**: Scales with traffic volume

### Traffic Distribution
- 80% traffic typically hits core payment APIs
- 15% billing and subscription operations  
- 5% analytics, support, and admin functions

### Optimization Strategies
- Use fractional CPUs (0.5) for light services
- Enable scale-to-zero for low-volume services
- Set appropriate min_instances for cold start sensitivity
- Monitor and adjust max_instances based on actual demand

This comprehensive payments domain example demonstrates how to organize complex business logic across multiple services while maintaining performance, security, and cost efficiency within the tiered architecture.