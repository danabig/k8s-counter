# Outputs: values other steps need. See them any time with "terraform output".

output "region" {
  value = var.region
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "kubeconfig_command" {
  description = "Run this once to point kubectl at the new cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "ecr_repository_url" {
  description = "Goes into the staging and production overlays' images: newName."
  value       = aws_ecr_repository.app.repository_url
}

output "github_deploy_role_arn" {
  description = "GitHub Actions assumes this role (Phase 4)."
  value       = aws_iam_role.github_deploy.arn
}
