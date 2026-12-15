# Sign-in with Amazon Cognito: a user pool (the list of users) with AWS's
# hosted login page, and an app client (our app's identity in that pool).
# Free for the first 10,000 monthly users.

resource "aws_cognito_user_pool" "users" {
  name = local.name

  # People sign up and sign in with their email address, and Cognito
  # emails them a code to prove it is theirs.
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  admin_create_user_config {
    allow_admin_create_user_only = false # anyone may sign up
  }

  password_policy {
    minimum_length    = 8
    require_lowercase = true
    require_numbers   = true
    require_symbols   = false
    require_uppercase = false
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  deletion_protection = var.protect_data ? "ACTIVE" : "INACTIVE"
}

# The hosted login page lives at https://<prefix>.auth.<region>.amazoncognito.com.
# The prefix must be unique across AWS, so it includes the account id.
resource "aws_cognito_user_pool_domain" "login" {
  domain       = "${local.name}-${data.aws_caller_identity.current.account_id}"
  user_pool_id = aws_cognito_user_pool.users.id
}

locals {
  # Until CloudFront exists, the only allowed callback is a local one, so the
  # client can be created now and the real address added in Phase 3.
  app_urls = var.enable_public_url ? ["https://${aws_cloudfront_distribution.app[0].domain_name}"] : ["http://localhost:8080"]
}

resource "aws_cognito_user_pool_client" "app" {
  name         = local.name
  user_pool_id = aws_cognito_user_pool.users.id

  # A "confidential" client: the app proves itself with a secret when it
  # swaps the login code for tokens (the OAuth "authorization code" flow).
  generate_secret                      = true
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email"]
  supported_identity_providers         = ["COGNITO"]

  # Where Cognito may send the browser back to (app/auth.py).
  callback_urls = [for u in local.app_urls : "${u}/callback"]
  logout_urls   = [for u in local.app_urls : "${u}/"]

  prevent_user_existence_errors = "ENABLED"
}
