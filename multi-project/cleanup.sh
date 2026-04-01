#!/bin/bash

# Multi-Project Cleanup Script
# Destroys the multi-project GCLB + PSC + Cloud Run architecture

set -e

echo "🧹 Multi-Project Terraform Cleanup Script"
echo "=========================================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${YELLOW}⚠️  WARNING: This will destroy ALL resources in both projects!${NC}"
echo -e "${YELLOW}This includes:${NC}"
echo "- External HTTPS Load Balancer"
echo "- SSL Certificates"
echo "- PSC Endpoints and Service Attachments"
echo "- Cloud Run Services"
echo "- Cloud SQL Database (and ALL data)"
echo "- VPC Networks and Subnets"
echo "- Service Accounts and Secrets"
echo ""

echo -n "Are you sure you want to proceed? Type 'yes' to confirm: "
read CONFIRM

if [[ "$CONFIRM" != "yes" ]]; then
    echo -e "${RED}❌ Cleanup cancelled.${NC}"
    exit 0
fi

echo ""
echo -e "${BLUE}Starting cleanup process...${NC}"

# Function to check if directory exists and has terraform files
check_terraform_dir() {
    local dir="$1"
    if [[ ! -d "$dir" ]]; then
        echo -e "${YELLOW}⚠️  Directory $dir does not exist, skipping...${NC}"
        return 1
    fi
    
    if [[ ! -f "$dir/main.tf" ]]; then
        echo -e "${YELLOW}⚠️  No Terraform configuration found in $dir, skipping...${NC}"
        return 1
    fi
    
    return 0
}

# Step 1: Destroy Load Balancer Project first (to break PSC connections)
echo -e "${BLUE}Step 1: Destroying Load Balancer Project${NC}"
echo -e "${BLUE}=======================================${NC}"

if check_terraform_dir "lb-project"; then
    cd lb-project
    
    if [[ -f "terraform.tfstate" ]] || [[ -f ".terraform/terraform.tfstate" ]]; then
        echo -e "${YELLOW}Destroying load balancer project resources...${NC}"
        terraform destroy -auto-approve
        echo -e "${GREEN}✅ Load balancer project destroyed${NC}"
    else
        echo -e "${YELLOW}⚠️  No Terraform state found in lb-project, skipping...${NC}"
    fi
    
    cd ..
else
    echo -e "${YELLOW}⚠️  Load balancer project directory not found or not configured${NC}"
fi

# Wait a moment for PSC connections to be properly cleaned up
echo -e "${YELLOW}Waiting 30 seconds for PSC connections to be cleaned up...${NC}"
sleep 30

# Step 2: Destroy Service Project
echo -e "${BLUE}Step 2: Destroying Service Project${NC}"
echo -e "${BLUE}==================================${NC}"

if check_terraform_dir "service-project"; then
    cd service-project
    
    if [[ -f "terraform.tfstate" ]] || [[ -f ".terraform/terraform.tfstate" ]]; then
        echo -e "${YELLOW}Destroying service project resources...${NC}"
        
        # Check if we need to set database password environment variable
        if grep -q "TF_VAR_db_password" terraform.tfvars.example 2>/dev/null; then
            echo -e "${YELLOW}Note: If prompted for database password, enter any value (resources will be destroyed anyway)${NC}"
        fi
        
        terraform destroy -auto-approve
        echo -e "${GREEN}✅ Service project destroyed${NC}"
    else
        echo -e "${YELLOW}⚠️  No Terraform state found in service-project, skipping...${NC}"
    fi
    
    cd ..
else
    echo -e "${YELLOW}⚠️  Service project directory not found or not configured${NC}"
fi

# Optional: Clean up Terraform state and configuration files
echo ""
echo -n "Do you want to clean up Terraform state files and generated config? (yes/no): "
read CLEANUP_FILES

if [[ "$CLEANUP_FILES" == "yes" ]]; then
    echo -e "${YELLOW}Cleaning up generated files...${NC}"
    
    # Clean up service project
    if [[ -d "service-project" ]]; then
        cd service-project
        rm -f terraform.tfvars
        rm -f terraform.tfstate*
        rm -f .terraform.lock.hcl
        rm -rf .terraform
        echo -e "${GREEN}✅ Service project files cleaned${NC}"
        cd ..
    fi
    
    # Clean up lb project
    if [[ -d "lb-project" ]]; then
        cd lb-project
        rm -f terraform.tfvars
        rm -f terraform.tfstate*
        rm -f .terraform.lock.hcl
        rm -rf .terraform
        echo -e "${GREEN}✅ Load balancer project files cleaned${NC}"
        cd ..
    fi
fi

echo ""
echo -e "${GREEN}🎉 Multi-Project Cleanup Completed!${NC}"
echo -e "${GREEN}====================================${NC}"

# Check for any remaining resources
echo -e "${BLUE}Cleanup verification:${NC}"
echo -e "${YELLOW}Please manually verify in the Google Cloud Console that all resources have been destroyed:${NC}"
echo ""
echo "Service Project:"
echo "- Cloud Run services"
echo "- Cloud SQL instances"
echo "- VPC networks"
echo "- Service attachments"
echo ""
echo "Load Balancer Project:"
echo "- Load balancers"
echo "- SSL certificates"
echo "- Forwarding rules"
echo "- PSC endpoints"
echo ""

echo -e "${YELLOW}Note: Some Google Cloud resources may take a few minutes to be fully deleted.${NC}"
echo -e "${YELLOW}DNS records need to be manually removed from your DNS provider.${NC}"

echo ""
echo -e "${GREEN}Cleanup script completed! 🧹${NC}"