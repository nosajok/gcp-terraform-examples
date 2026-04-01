#!/bin/bash

# Terraform Service Deployment Script
# This script helps you deploy either the simplified or full-featured service

set -e

echo "🚀 Terraform Service Deployment Script"
echo "======================================"

# Check if terraform is installed
if ! command -v terraform &> /dev/null; then
    echo "❌ Terraform is not installed. Please install Terraform first."
    echo "   https://learn.hashicorp.com/tutorials/terraform/install-cli"
    exit 1
fi

# Check if gcloud is installed
if ! command -v gcloud &> /dev/null; then
    echo "❌ Google Cloud CLI is not installed. Please install gcloud first."
    echo "   https://cloud.google.com/sdk/docs/install"
    exit 1
fi

# Function to validate project ID
validate_project() {
    local project_id="$1"
    if ! gcloud projects describe "$project_id" &> /dev/null; then
        echo "❌ Project '$project_id' not found or you don't have access."
        echo "   Please check your project ID and permissions."
        return 1
    fi
    echo "✅ Project '$project_id' is accessible."
    return 0
}

# Function to validate domain
validate_domain() {
    local domain="$1"
    if [[ ! "$domain" =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]*\.[a-zA-Z]{2,}$ ]]; then
        echo "❌ Invalid domain format: $domain"
        echo "   Please provide a valid domain like: myapp.example.com"
        return 1
    fi
    echo "✅ Domain format is valid: $domain"
    return 0
}

# Function to setup simplified version
setup_simplified() {
    echo ""
    echo "📦 Setting up Simplified Version (HTTPS Load Balancer → Cloud Run)"
    echo "================================================================="
    
    # Copy simplified files
    cp simplified-main.tf main.tf
    cp simplified-variables.tf variables.tf
    cp simplified-outputs.tf outputs.tf
    
    echo "✅ Copied simplified Terraform configuration files"
    
    # Create terraform.tfvars if it doesn't exist
    if [[ ! -f terraform.tfvars ]]; then
        cp simplified.tfvars.example terraform.tfvars
        echo "✅ Created terraform.tfvars from example"
    else
        echo "ℹ️  terraform.tfvars already exists, skipping creation"
    fi
}

# Function to setup full version
setup_full() {
    echo ""
    echo "📦 Setting up Full-Featured Version (includes VPC, Database, etc.)"
    echo "=================================================================="
    
    # Files are already in place (main.tf, variables.tf, outputs.tf)
    echo "✅ Using full-featured Terraform configuration files"
    
    # Create terraform.tfvars if it doesn't exist
    if [[ ! -f terraform.tfvars ]]; then
        cp terraform.tfvars.example terraform.tfvars
        echo "✅ Created terraform.tfvars from example"
    else
        echo "ℹ️  terraform.tfvars already exists, skipping creation"
    fi
}

# Function to collect user input
collect_input() {
    echo ""
    echo "📝 Configuration"
    echo "================"
    
    # Get project ID
    echo -n "Enter your Google Cloud Project ID: "
    read PROJECT_ID
    
    while ! validate_project "$PROJECT_ID"; do
        echo -n "Enter a valid Google Cloud Project ID: "
        read PROJECT_ID
    done
    
    # Get service name
    echo -n "Enter service name (lowercase, alphanumeric with hyphens): "
    read SERVICE_NAME
    
    while [[ ! "$SERVICE_NAME" =~ ^[a-z][a-z0-9-]*[a-z0-9]$ ]]; do
        echo "❌ Invalid service name. Use lowercase letters, numbers, and hyphens."
        echo -n "Enter service name: "
        read SERVICE_NAME
    done
    
    # Get domain name
    echo -n "Enter your domain name (e.g., myapp.example.com): "
    read DOMAIN_NAME
    
    while ! validate_domain "$DOMAIN_NAME"; do
        echo -n "Enter a valid domain name: "
        read DOMAIN_NAME
    done
    
    # For full version, get database password
    if [[ "$1" == "full" ]]; then
        echo -n "Enter database password (minimum 8 characters): "
        read -s DB_PASSWORD
        echo ""
        
        while [[ ${#DB_PASSWORD} -lt 8 ]]; do
            echo "❌ Password must be at least 8 characters long."
            echo -n "Enter database password: "
            read -s DB_PASSWORD
            echo ""
        done
    fi
}

# Function to update terraform.tfvars
update_tfvars() {
    local version="$1"
    
    echo ""
    echo "📄 Updating terraform.tfvars"
    echo "============================"
    
    # Update basic variables
    sed -i.bak "s/your-gcp-project-id/$PROJECT_ID/g" terraform.tfvars
    sed -i.bak "s/my-web-app/$SERVICE_NAME/g" terraform.tfvars
    sed -i.bak "s/myapp.example.com/$DOMAIN_NAME/g" terraform.tfvars
    
    # For simplified version, update my-app as well
    if [[ "$version" == "simplified" ]]; then
        sed -i.bak "s/my-app/$SERVICE_NAME/g" terraform.tfvars
    fi
    
    # For full version, set database password via environment variable
    if [[ "$version" == "full" ]]; then
        echo "export TF_VAR_db_password='$DB_PASSWORD'" > .env
        echo "✅ Database password set via environment variable"
        echo "ℹ️  Run 'source .env' before terraform commands"
    fi
    
    # Remove backup file
    rm -f terraform.tfvars.bak
    
    echo "✅ Updated terraform.tfvars with your configuration"
}

# Function to run terraform
run_terraform() {
    echo ""
    echo "🔧 Running Terraform"
    echo "==================="
    
    echo "Initializing Terraform..."
    terraform init
    
    echo "Planning deployment..."
    if [[ -f .env ]]; then
        source .env
    fi
    terraform plan
    
    echo ""
    echo "⚠️  Review the plan above carefully!"
    echo -n "Do you want to apply these changes? (yes/no): "
    read CONFIRM
    
    if [[ "$CONFIRM" == "yes" ]]; then
        echo "Applying Terraform configuration..."
        terraform apply -auto-approve
        
        echo ""
        echo "🎉 Deployment completed successfully!"
        echo ""
        echo "📋 Next Steps:"
        echo "1. Configure DNS to point $DOMAIN_NAME to:"
        terraform output load_balancer_ip
        echo "2. Wait 5-10 minutes for SSL certificate provisioning"
        echo "3. Test your service: https://$DOMAIN_NAME"
        echo ""
        echo "📊 Monitor your deployment:"
        echo "terraform output monitoring_urls"
        
    else
        echo "❌ Deployment cancelled."
        exit 0
    fi
}

# Main menu
echo "Choose deployment type:"
echo "1. Simplified (HTTPS Load Balancer → Cloud Run only)"
echo "2. Full-Featured (includes VPC, Database, Security features)"
echo ""
echo -n "Enter choice (1 or 2): "
read CHOICE

case $CHOICE in
    1)
        setup_simplified
        collect_input "simplified"
        update_tfvars "simplified"
        run_terraform
        ;;
    2)
        setup_full
        collect_input "full"
        update_tfvars "full"
        run_terraform
        ;;
    *)
        echo "❌ Invalid choice. Please run the script again."
        exit 1
        ;;
esac

echo ""
echo "🚀 Deployment script completed!"