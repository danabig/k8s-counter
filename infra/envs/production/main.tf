# The production environment: one call to the app-env module.
# Its state is separate from every other folder, so a mistake here can never
# touch the other environment or the cluster.
#
#   terraform init -backend-config=../../backend.hcl
#   terraform plan
#   terraform apply

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  backend "s3" {
    key = "envs/production/terraform.tfstate"
  }
}

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = {
      Project     = "k8s-counter"
      Stack       = "production"
      Environment = "production"
      ManagedBy   = "terraform"
    }
  }
}

variable "enable_public_url" {
  description = "Phase 3: set to true after the Ingress has created the load balancer."
  type        = bool
  default     = false
}

module "app" {
  source = "../../modules/app-env"

  env               = "production"
  cluster_name      = "counter"
  protect_data      = true
  enable_public_url = var.enable_public_url
}

output "configmap_values" {
  description = "Copy these into k8s/overlays/production/config.yaml."
  value       = module.app.configmap_values
}

output "public_url" {
  value = module.app.public_url
}

output "cognito_client_secret" {
  value     = module.app.cognito_client_secret
  sensitive = true
}
