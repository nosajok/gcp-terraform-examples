#!/bin/bash

# Tiered Architecture Deployment Script
# Deploys Tier 2 domains first, then Tier 1 federation layer

set -e  # Exit on any error

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TIER2_DIR="$SCRIPT_DIR/tier2-internal-alb"
TIER1_DIR="$SCRIPT_DIR/tier1-gclb" 
DOMAIN_SERVICES_DIR="$SCRIPT_DIR/domain-services"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m' 
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"  
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to check if required tools are installed
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check Terraform installation
    if ! command -v terraform &> /dev/null; then
        log_error "Terraform is not installed. Please install Terraform >= 1.0"
        exit 1
    fi
    
    TERRAFORM_VERSION=$(terraform version -json | jq -r '.terraform_version')
    log_info "Found Terraform version: $TERRAFORM_VERSION"
    
    # Check gcloud installation  
    if ! command -v gcloud &> /dev/null; then
        log_error "Google Cloud CLI is not installed. Please install gcloud"
        exit 1
    fi
    
    # Check if user is authenticated
    if ! gcloud auth list --filter=status:ACTIVE --format="value(account)" | grep -q @; then
        log_error "Please authenticate with gcloud: gcloud auth login"
        exit 1
    fi
    
    log_success "Prerequisites check passed"
}

# Function to deploy a single Tier 2 domain
deploy_tier2_domain() {
    local domain_name="$1"
    local domain_config_file="$2"
    
    log_info "Deploying Tier 2 domain: $domain_name"
    
    # Check if domain configuration exists
    if [[ ! -f "$domain_config_file" ]]; then
        log_error "Domain configuration not found: $domain_config_file"
        return 1
    fi
    
    # Check if terraform.tfvars already exists
    if [[ -f "$TIER2_DIR/terraform.tfvars" ]]; then
        log_warning "Backing up existing terraform.tfvars"
        cp "$TIER2_DIR/terraform.tfvars" "$TIER2_DIR/terraform.tfvars.backup.$(date +%s)"
    fi
    
    # Copy domain configuration
    log_info "Copying domain configuration for $domain_name"
    cp "$domain_config_file" "$TIER2_DIR/terraform.tfvars"
    
    # Deploy Tier 2 infrastructure
    cd "$TIER2_DIR"
    
    log_info "Initializing Terraform for Tier 2..."
    terraform init -input=false
    
    log_info "Planning Tier 2 deployment..."
    terraform plan -out="tier2-$domain_name.tfplan"
    
    log_info "Applying Tier 2 deployment..."
    terraform apply -auto-approve "tier2-$domain_name.tfplan"
    
    # Capture PSC Service Attachment URI
    PSC_URI=$(terraform output -raw psc_service_attachment_uri 2>/dev/null || echo "")
    
    if [[ -n "$PSC_URI" ]]; then
        log_success "Tier 2 deployment completed for $domain_name"
        log_info "PSC Service Attachment URI: $PSC_URI"
        
        # Store PSC URI for Tier 1 configuration
        echo "$domain_name=$PSC_URI" >> "$SCRIPT_DIR/psc_uris.txt"
    else
        log_error "Failed to retrieve PSC Service Attachment URI for $domain_name"
        return 1
    fi
    
    cd "$SCRIPT_DIR"
}

# Function to deploy Tier 1 federation
deploy_tier1() {
    log_info "Deploying Tier 1 Global Load Balancer Federation"
    
    # Check if Tier 1 configuration exists
    if [[ ! -f "$TIER1_DIR/terraform.tfvars" ]]; then
        if [[ -f "$TIER1_DIR/terraform.tfvars.example" ]]; then
            log_warning "terraform.tfvars not found. Please copy and customize terraform.tfvars.example"
            log_info "Example: cp $TIER1_DIR/terraform.tfvars.example $TIER1_DIR/terraform.tfvars" 
            return 1
        else
            log_error "No Tier 1 configuration found"
            return 1
        fi
    fi
    
    cd "$TIER1_DIR"
    
    log_info "Initializing Terraform for Tier 1..."
    terraform init -input=false
    
    log_info "Planning Tier 1 deployment..."
    terraform plan -out="tier1.tfplan"
    
    log_info "Applying Tier 1 deployment..."  
    terraform apply -auto-approve "tier1.tfplan"
    
    # Capture load balancer IP
    LB_IP=$(terraform output -raw load_balancer_ip 2>/dev/null || echo "")
    
    if [[ -n "$LB_IP" ]]; then
        log_success "Tier 1 deployment completed"
        log_info "Load Balancer IP: $LB_IP"
        
        # Display DNS configuration instructions
        log_info "Configure the following DNS A records:"
        terraform output -json dns_records | jq -r '.primary_domain | "  \(.name) → \(.value)"'
        terraform output -json dns_records | jq -r '.domain_records | to_entries[] | .value[] | "  \(.name) → \(.value)"'
    else
        log_error "Failed to retrieve Load Balancer IP"
        return 1
    fi
    
    cd "$SCRIPT_DIR"
}

# Function to verify deployment
verify_deployment() {
    log_info "Verifying deployment..."
    
    # Check if Tier 1 is deployed
    if [[ -f "$TIER1_DIR/terraform.tfstate" ]]; then
        cd "$TIER1_DIR"
        LB_IP=$(terraform output -raw load_balancer_ip 2>/dev/null || echo "")
        
        if [[ -n "$LB_IP" ]]; then
            log_info "Testing load balancer connectivity..."
            
            # Test HTTP redirect (should return 301/302)
            HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" "http://$LB_IP" || echo "000")
            if [[ "$HTTP_STATUS" =~ ^[23] ]]; then
                log_success "Load balancer HTTP endpoint is responding"
            else
                log_warning "Load balancer HTTP endpoint returned status: $HTTP_STATUS"  
            fi
            
            # Test HTTPS (may fail until SSL cert is provisioned)
            HTTPS_STATUS=$(curl -k -s -o /dev/null -w "%{http_code}" "https://$LB_IP" || echo "000")
            if [[ "$HTTPS_STATUS" =~ ^[23] ]]; then
                log_success "Load balancer HTTPS endpoint is responding"
            else
                log_warning "Load balancer HTTPS endpoint returned status: $HTTPS_STATUS (SSL cert may still be provisioning)"
            fi
        fi
        cd "$SCRIPT_DIR"
    fi
    
    log_info "Deployment verification completed"
}

# Function to display post-deployment instructions
show_post_deployment_info() {
    log_info "=== POST-DEPLOYMENT INSTRUCTIONS ==="
    echo
    log_info "1. SSL Certificate Provisioning:"
    echo "   • Managed SSL certificates can take 10-60 minutes to provision"
    echo "   • Ensure DNS records are configured before testing HTTPS"
    echo
    log_info "2. DNS Configuration:"
    echo "   • Configure A records for all domain hostnames to point to the load balancer IP"
    echo "   • Use the 'dns_records' output from Tier 1 terraform deployment"
    echo
    log_info "3. Testing Connectivity:"
    echo "   • Test HTTP: curl -v http://yourdomain.com (should redirect to HTTPS)"
    echo "   • Test HTTPS: curl -v https://yourdomain.com" 
    echo "   • Test domain routing: curl -v https://payments.yourdomain.com/health"
    echo
    log_info "4. Monitoring Setup:"
    echo "   • Configure Cloud Monitoring dashboards for load balancer metrics"
    echo "   • Set up alerting for health check failures"
    echo "   • Review Cloud Logging for access logs"
    echo
    log_info "5. Security Configuration:"
    echo "   • Review Cloud Armor security policy settings"
    echo "   • Configure API authentication for Cloud Run services"
    echo "   • Verify PSC connection approvals"
    echo
}

# Main deployment function
main() {
    echo "=== Tiered Architecture Deployment ==="
    echo
    
    # Parse command line options
    DEPLOY_TIER2=true
    DEPLOY_TIER1=true  
    DOMAIN_FILTER=""
    
    while [[ $# -gt 0 ]]; do
        case $1 in
            --tier1-only)
                DEPLOY_TIER2=false
                shift
                ;;
            --tier2-only)
                DEPLOY_TIER1=false
                shift
                ;;
            --domain)
                DOMAIN_FILTER="$2"
                shift 2
                ;;
            --help|-h)
                echo "Usage: $0 [OPTIONS]"
                echo
                echo "Options:"
                echo "  --tier1-only    Deploy only Tier 1 (assumes Tier 2 already deployed)"  
                echo "  --tier2-only    Deploy only Tier 2 domains"
                echo "  --domain NAME   Deploy only specific domain (requires --tier2-only)"
                echo "  --help, -h      Show this help message"
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                exit 1
                ;;
        esac
    done
    
    # Check prerequisites
    check_prerequisites
    
    # Initialize PSC URIs tracking file
    if [[ "$DEPLOY_TIER2" == true ]]; then
        > "$SCRIPT_DIR/psc_uris.txt"
    fi
    
    # Deploy Tier 2 domains
    if [[ "$DEPLOY_TIER2" == true ]]; then
        log_info "=== DEPLOYING TIER 2 DOMAINS ==="
        
        # Find available domain configurations
        DOMAIN_CONFIGS=($(find "$DOMAIN_SERVICES_DIR" -name "terraform.tfvars.example" -path "*/*/terraform.tfvars.example"))
        
        if [[ ${#DOMAIN_CONFIGS[@]} -eq 0 ]]; then
            log_warning "No domain configurations found in $DOMAIN_SERVICES_DIR"
            log_info "Please create domain configurations in domain-services/ subdirectories"
        else
            for config_file in "${DOMAIN_CONFIGS[@]}"; do
                domain_dir=$(dirname "$config_file")
                domain_name=$(basename "$domain_dir")
                
                # Skip if domain filter is specified and doesn't match
                if [[ -n "$DOMAIN_FILTER" && "$domain_name" != "$DOMAIN_FILTER" ]]; then
                    continue
                fi
                
                log_info "Found domain configuration: $domain_name"
                
                if deploy_tier2_domain "$domain_name" "$config_file"; then
                    log_success "Domain $domain_name deployed successfully"
                else
                    log_error "Failed to deploy domain $domain_name"
                    exit 1
                fi
                
                echo # Add spacing between domain deployments
            done
        fi
    fi
    
    # Deploy Tier 1 federation
    if [[ "$DEPLOY_TIER1" == true ]]; then
        log_info "=== DEPLOYING TIER 1 FEDERATION ==="
        
        # Display collected PSC URIs
        if [[ -f "$SCRIPT_DIR/psc_uris.txt" && -s "$SCRIPT_DIR/psc_uris.txt" ]]; then
            log_info "PSC Service Attachment URIs collected from Tier 2 deployments:" 
            cat "$SCRIPT_DIR/psc_uris.txt"
            echo
        fi
        
        if deploy_tier1; then
            log_success "Tier 1 federation deployed successfully"
        else
            log_error "Failed to deploy Tier 1 federation"
            exit 1
        fi
    fi
    
    # Verify deployment  
    verify_deployment
    
    # Show post-deployment instructions
    show_post_deployment_info
    
    log_success "=== DEPLOYMENT COMPLETED ==="
}

# Run main function
main "$@"