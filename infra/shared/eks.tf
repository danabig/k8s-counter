# The Kubernetes control plane: AWS runs the API server, etcd, scheduler and
# controllers for you, across several zones. You pay $0.10 an hour for it
# whether or not anything runs on it, which is why we tear it down between
# sessions.

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.30"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  # Stay on standard support. With "EXTENDED" (AWS's default) a cluster left
  # on an old version keeps running at $0.60 an hour instead of $0.10.
  upgrade_policy = {
    support_type = "STANDARD"
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets

  # The API server gets a public address so kubectl works from your Mac.
  # Every request still needs valid AWS credentials.
  endpoint_public_access       = true
  endpoint_public_access_cidrs = var.api_allowed_cidrs

  # Who may use kubectl: "access entries" map an AWS identity to Kubernetes
  # permissions. This line gives cluster admin to whoever runs
  # "terraform apply" (your dana-admin IAM user). GitHub Actions gets its own,
  # narrower entry in github.tf.
  enable_cluster_creator_admin_permissions = true

  # Pods get AWS permissions through EKS Pod Identity (see addons.tf), the
  # newer and simpler way, so the older IRSA setup is not needed.
  enable_irsa = false

  # EKS already encrypts Kubernetes Secrets with an AWS-owned key. A key of
  # our own would cost $1 a month and teach little here.
  create_kms_key    = false
  encryption_config = null

  enabled_log_types                      = var.enable_audit_logs ? ["audit"] : []
  create_cloudwatch_log_group            = var.enable_audit_logs
  cloudwatch_log_group_retention_in_days = 7

  # Our nodes are defined in nodes.tf, so the module's node security group
  # is not needed: managed nodes use the cluster's own security group.
  create_node_security_group = false

  # Add-ons are core cluster software that AWS installs and keeps updated.
  # These are needed before any node can join ("before_compute").
  # CoreDNS and metrics-server need nodes, so they are in addons.tf.
  addons = {
    vpc-cni = {
      # Gives every pod a real VPC IP address.
      before_compute = true
    }
    kube-proxy = {
      # Programs each node so a Service's address reaches its pods.
      before_compute = true
    }
    eks-pod-identity-agent = {
      # Hands pods short-lived AWS credentials for their IAM role.
      before_compute = true
    }
  }
}
