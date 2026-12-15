# The public HTTPS address, without buying a domain.
#
# Cognito only sends users back to https:// addresses, and a free HTTPS
# certificate needs a domain we do not have. CloudFront (AWS's CDN) gives
# every distribution a free https://dxxxxxxxx.cloudfront.net address, so we
# put one in front of the shared load balancer, per environment:
#
#   browser --HTTPS--> CloudFront --HTTP--> ALB --> pods in namespace <env>
#
# Both environments share one ALB, and CloudFront rewrites the Host header to
# the ALB's own name, so the ALB cannot route by host name. Instead each
# distribution adds a header, X-Counter-Env: <env>, and the Phase 3 Ingress
# routes on that header. Caching is off: every click reaches a pod.
#
# Turn on with enable_public_url = true once the Ingress has created the ALB.

# Find the ALB the AWS Load Balancer Controller made for the Ingress group,
# by the tags it puts on it.
data "aws_lb" "shared" {
  count = var.enable_public_url ? 1 : 0
  tags = {
    "elbv2.k8s.aws/cluster" = var.cluster_name
    "ingress.k8s.aws/stack" = var.alb_group_name
  }
}

# AWS-managed policies: never cache, and pass cookies, query strings and
# headers (except Host) through to the app.
data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer" {
  name = "Managed-AllViewerExceptHostHeader"
}

resource "aws_cloudfront_distribution" "app" {
  count = var.enable_public_url ? 1 : 0

  enabled     = true
  comment     = "k8s-counter ${var.env}"
  price_class = "PriceClass_100" # North America and Europe edges only: cheapest

  origin {
    origin_id   = "alb"
    domain_name = data.aws_lb.shared[0].dns_name

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only" # the ALB has no certificate (no domain)
      origin_ssl_protocols   = ["TLSv1.2"]
    }

    custom_header {
      name  = "X-Counter-Env"
      value = var.env
    }
  }

  default_cache_behavior {
    target_origin_id         = "alb"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer.id
    compress                 = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
