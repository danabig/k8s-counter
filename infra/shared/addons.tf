# Cluster software that needs nodes to run on.

# CoreDNS: the cluster's DNS, so a pod can reach a Service by its name.
resource "aws_eks_addon" "coredns" {
  cluster_name                = module.eks.cluster_name
  addon_name                  = "coredns"
  resolve_conflicts_on_create = "OVERWRITE"
  depends_on                  = [aws_eks_node_group.main]
}

# metrics-server: reports pod CPU and memory, which
# "kubectl top pods" and the HorizontalPodAutoscaler need.
resource "aws_eks_addon" "metrics_server" {
  cluster_name                = module.eks.cluster_name
  addon_name                  = "metrics-server"
  resolve_conflicts_on_create = "OVERWRITE"
  depends_on                  = [aws_eks_node_group.main]
}

# ---------------------------------------------------------------------------
# AWS Load Balancer Controller: watches for Ingress objects and creates an
# Application Load Balancer (ALB) for them. In Phase 3 both environments'
# Ingresses join one group, "counter", so they share one ALB.
#
# It needs AWS permissions (to create load balancers). With EKS Pod Identity,
# we give an IAM role to a Kubernetes ServiceAccount: any pod running as
# kube-system/aws-load-balancer-controller gets short-lived credentials for
# that role. No access keys exist anywhere.
module "lb_controller_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.12"

  name                            = "${var.cluster_name}-aws-lb-controller"
  attach_aws_lb_controller_policy = true # AWS's published permission list

  associations = {
    this = {
      cluster_name    = module.eks.cluster_name
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
    }
  }
}

resource "helm_release" "aws_lb_controller" {
  name       = "aws-load-balancer-controller"
  namespace  = "kube-system"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "3.8.0"

  values = [yamlencode({
    clusterName  = module.eks.cluster_name
    region       = var.region
    vpcId        = module.vpc.vpc_id
    replicaCount = 1 # one is plenty for learning; production runs 2
    serviceAccount = {
      name = "aws-load-balancer-controller"
    }
  })]

  depends_on = [
    aws_eks_node_group.main,
    aws_eks_addon.coredns,
    module.lb_controller_identity,
  ]
}
