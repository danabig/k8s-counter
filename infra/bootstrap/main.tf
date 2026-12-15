# Step 1 of the AWS setup: a place to keep Terraform state.
#
# Terraform remembers what it created in a "state" file: which real AWS
# resources belong to which blocks of code. If that file lives only on your
# laptop, nobody else (GitHub Actions, or you on another machine) can run
# Terraform safely, and losing it means Terraform forgets everything it made.
# So the other folders keep their state in this S3 bucket, and Terraform
# writes a small lock file next to it while it runs, so two runs at once
# cannot corrupt it.

data "aws_caller_identity" "current" {}

locals {
  # Bucket names are global across all of AWS, so add the account id.
  state_bucket = "k8s-counter-tfstate-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket" "state" {
  bucket = local.state_bucket

  # Refuse "terraform destroy" here: losing state is the one mistake that is
  # hard to undo. Remove this line on purpose if you ever close the project.
  lifecycle {
    prevent_destroy = true
  }
}

# Keep every old version of every state file, so a bad apply can be rolled
# back by restoring the previous version in the S3 console.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

# ...but forget versions older than 90 days, so the bucket never grows.
resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "expire-old-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
}

# State can contain secrets (for example a Cognito client secret), so
# encrypt it at rest and make sure it can never be made public.
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# The safety net: an email when spending passes $20 and $50 this month, and
# when AWS forecasts the month will end above $50. Budgets are free (the
# first two per account), and they alert; they never stop anything.
resource "aws_budgets_budget" "monthly" {
  count = var.create_budget ? 1 : 0

  name         = "k8s-counter-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    notification_type          = "ACTUAL"
    threshold                  = 40
    threshold_type             = "PERCENTAGE"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    notification_type          = "ACTUAL"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    notification_type          = "FORECASTED"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    subscriber_email_addresses = [var.alert_email]
  }
}
