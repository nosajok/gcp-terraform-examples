#!/bin/bash

# Multi-Project Deployment Script
# Deploys GCLB in one project and Cloud Run + Database in another via PSC

set -e

echo "🚀 Multi-Project Terraform Deployment Script"
echo "=============================================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Check prerequisites
echo -e "${BLUE}Checking prerequisites...${NC}"

if ! command -v terraform &> /dev/null; then
    echo -e "${RED}❌ Terraform is not installed. Please install Terraform first.${NC}"
    exit 1
fi

if ! command -v gcloud &> /dev/null; then
    echo -e "${RED}❌ Google Cloud CLI is not installed. Please install gcloud first.${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Prerequisites check passed${NC}"

# Function to validate project ID
validate_project() {
    local project_id="$1"
    local project_type="$2"
    
    if ! gcloud projects describe "$project_id" &> /dev/null; then
        echo -e "${RED}❌ $project_type project '$project_id' not found or you don't have access.${NC}"
        return 1
    fi
    echo -e "${GREEN}✅ $project_type project '$project_id' is accessible.${NC}"
    return 0
}

# Function to validate domain
validate_domain() {
    local domain="$1"
    if [[ ! "$domain" =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]*\.[a-zA-Z]{2,}$ ]]; then
        echo -e "${RED}❌ Invalid domain format: $domain${NC}"
        return 1
    fi
    echo -e "${GREEN}✅ Domain format is valid: $domain${NC}"
    return 0
}

# Collect configuration
echo -e "${BLUE}Configuration${NC}"
echo -e "${BLUE}==============${NC}"

echo -n "Enter your service project ID (Cloud Run + Database): "
read SERVICE_PROJECT_ID

echo -n "Enter your load balancer project ID (HTTPS LB): "
read LB_PROJECT_ID

echo -n "Enter service name (lowercase, alphanumeric with hyphens): "
read SERVICE_NAME

echo -n "Enter your domain name (e.g., myapp.example.com): "
read DOMAIN_NAME

echo -n "Enter database password (minimum 8 characters): "
read -s DB_PASSWORD
echo ""

# Validate inputs
while ! validate_project "$SERVICE_PROJECT_ID" "Service"; do
    echo -n "Enter a valid service project ID: "
    read SERVICE_PROJECT_ID
done

while ! validate_project "$LB_PROJECT_ID" "Load Balancer"; do
    echo -n "Enter a valid load balancer project ID: "
    read LB_PROJECT_ID
done

while [[ ! "$SERVICE_NAME" =~ ^[a-z][a-z0-9-]*[a-z0-9]$ ]]; do
    echo -e "${RED}❌ Invalid service name. Use lowercase letters, numbers, and hyphens.${NC}"
    echo -n "Enter service name: "
    read SERVICE_NAME
done

while ! validate_domain "$DOMAIN_NAME"; do
    echo -n "Enter a valid domain name: "
    read DOMAIN_NAME
done

while [[ ${#DB_PASSWORD} -lt 8 ]]; do
    echo -e "${RED}❌ Password must be at least 8 characters long.${NC}"
    echo -n "Enter database password: "
    read -s DB_PASSWORD
    echo ""
done

echo -e "${BLUE}Region configuration${NC}"
echo -n "Enter deployment region [us-central1]: "
read REGION
REGION=${REGION:-us-central1}

# Confirmation
echo -e "${YELLOW}Deployment Configuration:${NC}"
echo "Service Project: $SERVICE_PROJECT_ID"
echo "Load Balancer Project: $LB_PROJECT_ID"
echo "Service Name: $SERVICE_NAME"
echo "Domain: $DOMAIN_NAME"
echo "Region: $REGION"
echo ""

echo -n "Proceed with deployment? (yes/no): "
read CONFIRM

if [[ "$CONFIRM" != "yes" ]]; then
    echo -e "${RED}❌ Deployment cancelled.${NC}"
    exit 0
fi

# Step 1: Deploy Service Project
echo -e "${BLUE}Step 1: Deploying Service Project (Cloud Run + Database + PSC Service Attachment)${NC}"
echo -e "${BLUE}===============================================================================${NC}"

cd service-project

# Create terraform.tfvars for service project
cat > terraform.tfvars <<EOF
service_project_id = "$SERVICE_PROJECT_ID"
service_name       = "$SERVICE_NAME"
region             = "$REGION"

database_name = "${SERVICE_NAME//-/_}_db"
db_user       = "app_user"

container_image        = "gcr.io/google-samples/hello-app:2.0"
cloud_run_cpu         = "1"
cloud_run_memory      = "512Mi"
min_instance_count    = 0
max_instance_count    = 10

db_tier                     = "db-f1-micro"
enable_deletion_protection  = false

health_check_path = "/"

allowed_consumer_projects = [
  {
    project_id       = "$LB_PROJECT_ID"
    connection_limit = 10
  }
]

labels = {
  managed-by  = "terraform"
  project     = "multi-project-service"
  environment = "dev"
}
EOF

# Set database password as environment variable
export TF_VAR_db_password="$DB_PASSWORD"

echo -e "${YELLOW}Initializing Terraform for service project...${NC}"
terraform init

echo -e "${YELLOW}Planning service project deployment...${NC}"
terraform plan

echo -e "${YELLOW}Applying service project deployment...${NC}"
terraform apply -auto-approve

# Get PSC Service Attachment URI
PSC_URI=$(terraform output -raw psc_service_attachment_uri)
echo -e "${GREEN}✅ Service project deployed successfully${NC}"
echo -e "${GREEN}PSC Service Attachment URI: $PSC_URI${NC}"

# Step 2: Deploy Load Balancer Project
echo -e "${BLUE}Step 2: Deploying Load Balancer Project (External HTTPS LB + PSC Endpoint)${NC}"
echo -e "${BLUE}============================================================================${NC}"

cd ../lb-project

# Create terraform.tfvars for LB project
cat > terraform.tfvars <<EOF
lb_project_id  = "$LB_PROJECT_ID"
service_name   = "$SERVICE_NAME"
domain_name    = "$DOMAIN_NAME"
region         = "$REGION"

psc_service_attachment_uri = "$PSC_URI"

enable_cdn = true

health_check_path = "/"

enable_cloud_armor         = false
rate_limit_requests        = 1000
rate_limit_interval        = 60
rate_limit_ban_duration    = 300

labels = {
  managed-by  = "terraform"
  project     = "multi-project-lb"
  environment = "dev"
}
EOF

echo -e "${YELLOW}Initializing Terraform for load balancer project...${NC}"
terraform init

echo -e "${YELLOW}Planning load balancer project deployment...${NC}"
terraform plan

echo -e "${YELLOW}Applying load balancer project deployment...${NC}"
terraform apply -auto-approve

# Get external IP
EXTERNAL_IP=$(terraform output -raw external_lb_ip)
echo -e "${GREEN}✅ Load balancer project deployed successfully${NC}"

# Final instructions
echo ""
echo -e "${GREEN}🎉 Multi-Project Deployment Completed Successfully!${NC}"
echo -e "${GREEN}===========================================${NC}"
echo ""
echo -e "${YELLOW}📋 Next Steps:${NC}"
echo "1. Configure DNS to point $DOMAIN_NAME to: $EXTERNAL_IP"
echo "   - Create an A record in your DNS provider"
echo "   - Name: $DOMAIN_NAME"
echo "   - Type: A"
echo "   - Value: $EXTERNAL_IP"
echo ""
echo "2. Wait 5-10 minutes for SSL certificate provisioning"
echo ""
echo "3. Test your service:"
echo "   - HTTPS: https://$DOMAIN_NAME"
echo "   - HTTP (redirects): http://$DOMAIN_NAME"
echo ""
echo -e "${YELLOW}📊 Monitoring URLs:${NC}"
terraform output monitoring_urls
echo ""
echo -e "${YELLOW}🧪 Test Commands:${NC}"
echo "curl -I https://$DOMAIN_NAME"
echo "curl -I http://$DOMAIN_NAME"
echo ""
echo -e "${BLUE}Architecture:${NC}"
echo "Internet → HTTPS LB ($LB_PROJECT_ID) → PSC → Cloud Run ($SERVICE_PROJECT_ID)"
echo ""
echo -e "${GREEN}Deployment script completed! 🚀${NC}"