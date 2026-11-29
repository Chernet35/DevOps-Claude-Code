---
name: scaffold-terraform
description: Generate a production-grade Terraform project structure with modular layout, backend config, and standardised variable conventions.
metadata:
  type: skill
  scope: project
---

# scaffold-terraform

Bootstrap a clean, modular Terraform project. Run this in an empty directory or at the root of a new Terraform workspace.

## Usage

```bash
/scaffold-terraform [project=] [region=] [backend=]
```

## Output structure

```
├── main.tf              # Provider config, module calls
├── variables.tf         # All input variables
├── outputs.tf           # All output values
├── terraform.tfvars     # Default variable values
├── backend.tf           # S3 + DynamoDB backend (optional)
├── providers.tf         # Provider requirements & version pins
├── versions.tf          # Terraform & provider version constraints
├── locals.tf            # Computed local values
├── data.tf              # Data source declarations
├── modules/
│   ├── networking/      # VPC, subnets, gateways
│   ├── compute/         # EC2, ASG, spot fleets
│   └── storage/         # S3, RDS, EFS
├── environments/
│   ├── dev.tfvars
│   ├── staging.tfvars
│   └── prod.tfvars
├── .gitignore
└── README.md
```

## Generated file contents

### `versions.tf`

```hcl
terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}
```

### `providers.tf`

```hcl
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = var.tags
  }
}
```

### `variables.tf`

```hcl
variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Deployment stage: dev, staging, or prod"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be dev, staging, or prod."
  }
}

variable "project_name" {
  description = "Short project identifier used in resource naming"
  type        = string
}

variable "tags" {
  description = "Map of tags applied to every resource"
  type        = map(string)
  default     = {}
}
```

### `outputs.tf`

```hcl
output "aws_region" {
  description = "AWS region resources are deployed into"
  value       = var.aws_region
}
```

### `locals.tf`

```hcl
locals {
  name_prefix = "${var.project_name}-${var.environment}"
}
```

### `backend.tf`

```hcl
terraform {
  backend "s3" {
    bucket         = "REPLACE-ME-terraform-state"
    key            = "REPLACE-ME/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "REPLACE-ME-terraform-locks"
  }
}
```

### `environments/prod.tfvars`

```hcl
environment = "prod"
aws_region  = "us-east-1"
tags = {
  Environment = "prod"
  ManagedBy   = "terraform"
}
```

## Options

| Variable | Default | Description |
|---|---|---|
| `project` | `my-project` | Project name used in naming prefixes |
| `region` | `us-east-1` | Default AWS region |
| `backend` | `"s3"` or `"local"` | State storage backend |

## Post-scaffold steps

1. Replace `REPLACE-ME` values in `backend.tf` with real bucket and DynamoDB table names.
2. Run `terraform init` to initialise the backend.
3. Run `terraform validate` to confirm the structure is correct.
4. Remove unused module directories (`modules/` subdirs you don't need).
5. Commit the scaffold before writing any resource code.