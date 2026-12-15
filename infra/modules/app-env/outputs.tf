output "table_name" {
  value = aws_dynamodb_table.counters.name
}

output "pod_role_arn" {
  value = aws_iam_role.pod.arn
}

output "log_group" {
  value = aws_cloudwatch_log_group.app.name
}

output "public_url" {
  description = "The environment's HTTPS address, once enable_public_url is on."
  value       = var.enable_public_url ? "https://${aws_cloudfront_distribution.app[0].domain_name}" : null
}

output "cognito_client_secret" {
  description = "Goes into the Kubernetes Secret, never into git. Show it with: terraform output -raw cognito_client_secret"
  value       = aws_cognito_user_pool_client.app.client_secret
  sensitive   = true
}

# Everything k8s/overlays/<env>/config.yaml needs, ready to copy.
output "configmap_values" {
  value = {
    APP_ENV              = var.env
    AUTH_MODE            = "cognito"
    AWS_REGION           = data.aws_region.current.region
    DYNAMODB_TABLE       = aws_dynamodb_table.counters.name
    COGNITO_REGION       = data.aws_region.current.region
    COGNITO_USER_POOL_ID = aws_cognito_user_pool.users.id
    COGNITO_CLIENT_ID    = aws_cognito_user_pool_client.app.id
    COGNITO_DOMAIN       = "https://${aws_cognito_user_pool_domain.login.domain}.auth.${data.aws_region.current.region}.amazoncognito.com"
    PUBLIC_URL           = var.enable_public_url ? "https://${aws_cloudfront_distribution.app[0].domain_name}" : "TODO: set enable_public_url = true (Phase 3)"
  }
}
