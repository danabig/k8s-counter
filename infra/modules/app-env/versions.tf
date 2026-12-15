# A module declares the providers it needs but never configures them: the
# caller (envs/staging, envs/production) passes in its configured provider.
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
