# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Purpose

A collection of standalone Terraform examples for deploying Cloud Run services on GCP with different load balancing and networking patterns. Each top-level directory is an independent example; there is no shared module or shared state between them.

## Terraform Workflow

Every example follows the same workflow:

```bash
cp terraform.tfvars.example terraform.tfvars   # configure required variables
terraform init
terraform plan
terraform apply
terraform output   # retrieve IPs, URIs, etc. for post-deploy steps
terraform destroy  # clean up
```

Database passwords must be supplied via environment variable to avoid committing them:
```bash
export TF_VAR_db_password='your-secure-password'
```

Examples with multiple sub-directories (multi-project, tiered-architecture) must be deployed in dependency order: service/domain infrastructure first, then the load balancer layer. The `deploy.sh` scripts in those directories encode this order.

## Examples and Architecture Patterns

### `terraform-service-example/` — Single-project, full-featured

```
Internet → External HTTPS LB (managed SSL) → Serverless NEG → Cloud Run
                                               Cloud SQL (private VPC)
```

Includes: custom VPC, Cloud SQL PostgreSQL, VPC Connector, Secret Manager for DB password, dedicated service account. Use this as a production-ready starting point.

### `terraform-service-simplified-example/` — Single-project, minimal

```
Internet → External HTTPS LB (managed SSL) → Serverless NEG → Cloud Run
```

No database or custom VPC. Use the `simplified-*.tf` files (copy them to `main.tf`, `variables.tf`, `outputs.tf`) for the minimal pattern; the non-prefixed files in the same directory are the full-featured version.

### `multi-project/` — Cross-project via Private Service Connect

```
Internet → LB Project (External HTTPS LB + PSC Endpoint)
                ↓ PSC connection
           Service Project (Internal LB + Cloud Run + Cloud SQL + PSC Service Attachment)
```

Deploy `service-project/` first, capture `psc_service_attachment_uri` from its outputs, then deploy `lb-project/` referencing that URI. Provides network isolation and separate IAM/cost boundaries between the LB team and the application team.

### `tiered-architecture/` — Federation of 50+ Internal ALBs for 600+ Cloud Run services

```
Internet → Tier 1: Global LB (host-based, up to 50 domains)
                ↓ PSC (one attachment per domain)
           Tier 2: Internal ALBs (path-based, 20–50 services each)
                ↓
           Cloud Run services
```

Overcomes GCLB hard limits (50 host rules, 50 backend services). Deploy `tier2-internal-alb/` once per domain, collect all PSC Service Attachment URIs, then deploy `tier1-gclb/` with all domain configurations. Domain service distribution examples are in `domain-services/`.

## Conventions

**Resource naming**: `${var.service_name}-<resource-type>[-${random_id.suffix.hex}]`. The random suffix prevents naming collisions when redeploying and is appended to resources whose names must be globally unique (e.g., Cloud SQL instances, secret names).

**Provider version**: Google provider `~> 5.0`, Terraform `>= 1.0`.

**API enablement**: Each example enables required GCP APIs (`google_project_service`) as Terraform resources with `disable_dependent_services = false`.

**SSL certificates**: Always Google-managed (`google_compute_managed_ssl_certificate`). DNS must point to the load balancer IP before the certificate can provision (can take 5–60 minutes). Check status with `gcloud compute ssl-certificates describe <name> --global`.

**PSC approval**: Service attachments use `ACCEPT_AUTOMATIC` in these examples. In production, switch to `ACCEPT_MANUAL` and whitelist specific consumer projects.

**Variable patterns**: `service_name` drives all resource names. `domain_name` is optional in single-project examples; when empty, the HTTPS forwarding rule and SSL cert are skipped (HTTP only).
