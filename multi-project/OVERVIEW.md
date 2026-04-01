# Multi-Project Architecture: Complete Structure

This directory contains a complete multi-project Terraform setup that separates the Google Cloud Load Balancer from the Cloud Run service + database using Private Service Connect (PSC) for secure connectivity.

## 📁 Directory Structure

```
multi-project/
├── 📄 README.md                    # Comprehensive documentation
├── 🚀 deploy.sh                    # Automated deployment script
├── 🧹 cleanup.sh                   # Automated cleanup script
├── service-project/                # Cloud Run + Database + PSC Service Attachment
│   ├── main.tf                     # Service project infrastructure
│   ├── variables.tf                # Service project variables
│   ├── outputs.tf                  # Service project outputs
│   └── terraform.tfvars.example    # Service project configuration template
└── lb-project/                     # External HTTPS LB + PSC Endpoint  
    ├── main.tf                     # Load balancer infrastructure
    ├── variables.tf                # Load balancer variables
    ├── outputs.tf                  # Load balancer outputs
    └── terraform.tfvars.example    # Load balancer configuration template
```

## 🏗️ Architecture Pattern

```
🌐 Internet Client
       ↓ HTTPS (443)
┌─────────────────────────┐
│   Load Balancer Project │ 
│  🔐 SSL Certificate     │
│  ⚖️  Global Load Balancer│
│  📡 PSC Endpoint        │
└─────────────────────────┘
       ↓ Private Service Connect
┌─────────────────────────┐
│   Service Project       │
│  🏃 Cloud Run Service   │
│  🗄️  Cloud SQL Database │
│  🔗 PSC Service Attachment │
└─────────────────────────┘
```

## 🚀 Quick Start

### Option 1: Automated Deployment (Recommended)

```bash
cd multi-project
./deploy.sh
```

The script will:
1. ✅ Validate prerequisites
2. 📝 Collect configuration (project IDs, domain, etc.)
3. 🏗️  Deploy service project first
4. 🔗 Deploy load balancer project with PSC connection
5. 📊 Provide monitoring URLs and next steps

### Option 2: Manual Deployment

```bash
# 1. Deploy Service Project
cd service-project
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values
export TF_VAR_db_password='your-password'
terraform init && terraform apply

# 2. Get PSC URI for LB project
terraform output psc_service_attachment_uri

# 3. Deploy Load Balancer Project  
cd ../lb-project
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with PSC URI from step 2
terraform init && terraform apply
```

## 🔧 Configuration Required

### Service Project (`service-project/terraform.tfvars`)
```hcl
service_project_id = "your-service-project-id"
service_name       = "my-web-app"
# Database password via: export TF_VAR_db_password='password'
```

### Load Balancer Project (`lb-project/terraform.tfvars`)  
```hcl
lb_project_id = "your-lb-project-id"
domain_name   = "myapp.example.com"
psc_service_attachment_uri = "projects/.../serviceAttachments/..."
```

## 📋 Prerequisites

- ✅ Two GCP projects with billing enabled
- ✅ Domain name you control
- ✅ Terraform >= 1.0
- ✅ Google Cloud CLI configured
- ✅ IAM permissions: `roles/editor` or equivalent

## 🧪 Testing After Deployment

```bash
# Test HTTPS (main service)
curl -I https://myapp.example.com

# Test HTTP redirect
curl -I http://myapp.example.com

# Check SSL certificate
openssl s_client -connect myapp.example.com:443 < /dev/null
```

## 🧹 Cleanup

```bash
cd multi-project
./cleanup.sh
```

⚠️ **Warning**: This destroys ALL resources including the database and its data!

## 🆚 Comparison with Single-Project Setup

| Feature | Single Project | Multi-Project PSC |
|---------|---------------|-------------------|
| **Security** | ⚠️ Shared network | ✅ Network isolation |
| **Compliance** | ❌ Mixed boundaries | ✅ Clear separation |
| **Operations** | 🟡 Single team | ✅ Team separation |
| **Cost Mgmt** | ❌ Mixed billing | ✅ Clear allocation |
| **Complexity** | 🟢 Simple | 🟡 Moderate |
| **Connectivity** | 🟢 Direct | 🔗 PSC (private) |

## 🔍 Key Benefits

### 🔒 Security
- **Network Isolation**: Services in separate VPCs
- **Private Connectivity**: PSC eliminates internet exposure
- **Principle of Least Privilege**: Project-level IAM separation

### 🏢 Operational  
- **Team Separation**: LB team vs application team
- **Independent Scaling**: Scale projects separately
- **Clear Boundaries**: Distinct responsibilities

### 📊 Compliance
- **Data Residency**: App data stays in service project
- **Audit Trails**: Separate logs per project
- **Access Control**: Different IAM per project

## 📚 Documentation

- 📖 **[README.md](README.md)**: Complete setup and troubleshooting guide
- 🏗️ **Architecture**: Detailed component explanations
- 🔧 **Configuration**: Advanced customization options
- 🐛 **Troubleshooting**: Common issues and solutions
- 💰 **Cost Optimization**: Tips for different environments

## 🆘 Support

If you encounter issues:

1. 📖 Check the comprehensive [README.md](README.md)
2. 🔍 Review Terraform outputs for connection details
3. 🧪 Use provided test commands to validate setup
4. 🔧 Check Google Cloud Console for resource status

---

**Ready to deploy?** Run `./deploy.sh` to get started! 🚀