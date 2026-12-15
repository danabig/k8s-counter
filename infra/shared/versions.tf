terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    # Helm installs Kubernetes add-ons (the load balancer controller and
    # Fluent Bit) into the cluster this same folder creates.
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }

  # Remote state in the bucket made by infra/bootstrap. The bucket name comes
  # from infra/backend.hcl:
  #   terraform init -backend-config=../backend.hcl
  backend "s3" {
    key = "shared/terraform.tfstate"
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "k8s-counter"
      Stack     = "shared"
      ManagedBy = "terraform"
    }
  }
}

# Helm talks to the cluster's Kubernetes API. It signs in the same way
# kubectl does: by running "aws eks get-token" with your AWS profile.
provider "helm" {
  kubernetes = {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", var.region]
    }
  }
}
