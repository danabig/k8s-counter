# Lets GitHub Actions deploy without any AWS keys stored in GitHub.
#
# How it works (OpenID Connect, "OIDC"): when a workflow runs, GitHub gives it
# a signed token saying "I am repo X, branch Y, environment Z". AWS trusts
# GitHub's signature (the provider below), checks the claims against the
# role's trust policy, and hands back credentials valid for one hour.

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "github_deploy" {
  name = "${var.cluster_name}-github-deploy"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        # Only this repo, and only the main branch or a job that runs in one
        # of the GitHub environments (production needs an approval there).
        # Pull requests from forks can never match.
        StringLike = {
          "token.actions.githubusercontent.com:sub" = concat(
            ["repo:${var.github_repo}:ref:refs/heads/main"],
            [for ns in var.app_namespaces : "repo:${var.github_repo}:environment:${ns}"],
          )
        }
      }
    }]
  })
}

# What the role may do in AWS: push images to our one ECR repo, and look up
# the cluster's address.
resource "aws_iam_role_policy" "github_deploy" {
  name = "push-image-and-find-cluster"
  role = aws_iam_role.github_deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "EcrLogin"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid    = "EcrPush"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeImages",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
        ]
        Resource = aws_ecr_repository.app.arn
      },
      {
        Sid      = "FindCluster"
        Effect   = "Allow"
        Action   = "eks:DescribeCluster"
        Resource = module.eks.cluster_arn
      },
    ]
  })
}

# What the role may do inside Kubernetes: edit objects in the app
# namespaces only. It cannot touch kube-system or other namespaces.
resource "aws_eks_access_entry" "github_deploy" {
  cluster_name  = module.eks.cluster_name
  principal_arn = aws_iam_role.github_deploy.arn
}

resource "aws_eks_access_policy_association" "github_deploy" {
  cluster_name  = module.eks.cluster_name
  principal_arn = aws_iam_role.github_deploy.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"

  access_scope {
    type       = "namespace"
    namespaces = var.app_namespaces
  }

  depends_on = [aws_eks_access_entry.github_deploy]
}
