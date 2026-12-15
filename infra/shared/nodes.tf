# The worker nodes: EC2 instances where your pods actually run.
#
# This is written out by hand (rather than through the EKS module) so you
# can see each piece, and so changing var.node_count really resizes the
# group: "terraform apply -var node_count=1" takes a node away.

# Nodes need an IAM role: permission to join the cluster, to set up pod
# networking, and to pull images from ECR.
resource "aws_iam_role" "nodes" {
  name = "${var.cluster_name}-nodes"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "nodes" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly",
  ])
  role       = aws_iam_role.nodes.name
  policy_arn = each.value
}

# A managed node group: EKS launches the instances with the right image
# (Amazon Linux 2023 for EKS), joins them to the cluster, and replaces them
# one at a time when you upgrade.
resource "aws_eks_node_group" "main" {
  cluster_name    = module.eks.cluster_name
  node_group_name = "main"
  node_role_arn   = aws_iam_role.nodes.arn
  subnet_ids      = module.vpc.public_subnets

  version        = module.eks.cluster_version # nodes follow the control plane
  ami_type       = "AL2023_x86_64_STANDARD"
  instance_types = [var.node_instance_type]
  capacity_type  = var.node_capacity_type
  disk_size      = 20

  scaling_config {
    desired_size = var.node_count
    min_size     = 1
    max_size     = 3
  }

  update_config {
    max_unavailable = 1 # during upgrades, replace one node at a time
  }

  labels = {
    "k8s-counter/pool" = "main"
  }

  depends_on = [aws_iam_role_policy_attachment.nodes]
}
