data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

locals {
  name = "counter-${var.env}"
}

# ---------------------------------------------------------------------------
# The counters: one DynamoDB table per environment, one item per user.
# On-demand billing means no capacity to plan and pennies at this traffic.
resource "aws_dynamodb_table" "counters" {
  name         = local.name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "user_id"

  attribute {
    name = "user_id"
    type = "S"
  }

  deletion_protection_enabled = var.protect_data
}

# ---------------------------------------------------------------------------
# The pod's AWS identity, with EKS Pod Identity.
#
# 1. An IAM role that only the EKS Pod Identity service may assume.
# 2. A policy allowing exactly what the app does: read, increment, and
#    check (readiness probe) its own table. Nothing else, not even the other
#    environment's table.
# 3. An association: "pods in namespace <env> running as ServiceAccount
#    counter get this role". The Pod Identity Agent on each node then hands
#    those pods credentials that rotate automatically. No keys anywhere.
resource "aws_iam_role" "pod" {
  name = "${local.name}-pod"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy" "pod" {
  name = "own-table-only"
  role = aws_iam_role.pod.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "dynamodb:DescribeTable", # readiness probe
        "dynamodb:GetItem",       # show the counter
        "dynamodb:UpdateItem",    # +1 (atomic ADD)
      ]
      Resource = aws_dynamodb_table.counters.arn
    }]
  })
}

resource "aws_eks_pod_identity_association" "app" {
  cluster_name    = var.cluster_name
  namespace       = var.env
  service_account = var.service_account
  role_arn        = aws_iam_role.pod.arn
}
