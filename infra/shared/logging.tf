# Level 2 logging: Fluent Bit ships the app's JSON log lines to CloudWatch.
#
# Kubernetes writes every container's stdout to a file on its node, under
# /var/log/containers/<pod>_<namespace>_<container>-<id>.log. Fluent Bit runs
# as a DaemonSet (one pod per node), tails those files, adds Kubernetes
# details (pod, namespace, labels), and sends each line to CloudWatch Logs.
#
# We only collect the app namespaces, and each one goes to its own log group,
# /counter/<namespace>, which infra/modules/app-env creates with a 7-day
# retention. Anything that does not match lands in /counter/other.

resource "aws_cloudwatch_log_group" "other" {
  name              = "/counter/other"
  retention_in_days = 7
}

# Fluent Bit's IAM role: it may only write to log groups under /counter/.
resource "aws_iam_role" "fluent_bit" {
  name = "${var.cluster_name}-fluent-bit"

  # Trust policy for EKS Pod Identity: the EKS service hands this role to
  # pods whose ServiceAccount is linked to it (the association below).
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy" "fluent_bit" {
  name = "write-counter-logs"
  role = aws_iam_role.fluent_bit.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogStream",
        "logs:DescribeLogStreams",
        "logs:PutLogEvents",
      ]
      Resource = [
        "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:/counter/*",
        "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:/counter/*:*",
      ]
    }]
  })
}

data "aws_caller_identity" "current" {}

resource "aws_eks_pod_identity_association" "fluent_bit" {
  cluster_name    = module.eks.cluster_name
  namespace       = "kube-system"
  service_account = "aws-for-fluent-bit"
  role_arn        = aws_iam_role.fluent_bit.arn
}

resource "helm_release" "fluent_bit" {
  name       = "aws-for-fluent-bit"
  namespace  = "kube-system"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-for-fluent-bit"
  version    = "0.2.1"

  values = [yamlencode({
    serviceAccount = {
      create = true
      name   = "aws-for-fluent-bit"
    }
    input = {
      # Only the app's namespaces (file names contain _<namespace>_).
      path = join(",", [for ns in var.app_namespaces : "/var/log/containers/*_${ns}_*.log"])
    }
    filter = {
      # The app logs JSON; parse it into fields (under "data") so CloudWatch
      # Logs Insights can filter on data.status, data.pod and so on, and drop
      # the raw text copy to halve the volume.
      mergeLog = "On"
      keepLog  = "Off"
    }
    cloudWatchLogs = {
      enabled           = true
      region            = var.region
      logGroupName      = aws_cloudwatch_log_group.other.name
      logGroupTemplate  = "/counter/$kubernetes['namespace_name']"
      logStreamPrefix   = "pod-"
      logStreamTemplate = "$kubernetes['pod_name']"
      autoCreateGroup   = false # log groups (and their retention) come from Terraform
    }
  })]

  depends_on = [
    aws_eks_node_group.main,
    aws_eks_addon.coredns,
    aws_eks_pod_identity_association.fluent_bit,
  ]
}
