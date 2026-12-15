# Which Terraform and which providers this folder needs.
# A *provider* is the plugin that talks to one API; here only AWS.
terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0" # any 6.x, never a breaking 7.0
    }
  }

  # No "backend" block: this folder keeps its state in a local file,
  # terraform.tfstate, because the S3 bucket it creates does not exist yet.
  # It is the only folder that does this. The file is in .gitignore; keep it
  # (it is small and holds no secrets), or import the bucket again if lost.
}

provider "aws" {
  region = var.region

  # Every resource gets these tags, so the Billing console can show what
  # this project costs.
  default_tags {
    tags = {
      Project   = "k8s-counter"
      Stack     = "bootstrap"
      ManagedBy = "terraform"
    }
  }
}
