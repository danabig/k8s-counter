# One environment of the app. envs/staging and envs/production both call this
# module; only these inputs differ between them.

variable "env" {
  description = "Environment name: staging or production. Also the Kubernetes namespace."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.env))
    error_message = "env must be a short lowercase name, like staging."
  }
}

variable "cluster_name" {
  description = "The EKS cluster from infra/shared."
  type        = string
  default     = "counter"
}

variable "service_account" {
  description = "The app's Kubernetes ServiceAccount (k8s/base/serviceaccount.yaml)."
  type        = string
  default     = "counter"
}

variable "protect_data" {
  description = "Turn on deletion protection for the DynamoDB table and the Cognito user pool, so 'terraform destroy' refuses to delete users and counters."
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "How long CloudWatch keeps this environment's logs."
  type        = number
  default     = 7
}

variable "enable_public_url" {
  description = "Create the CloudFront HTTPS address in front of the shared load balancer. Turn on in Phase 3, after the app's Ingress has created the load balancer."
  type        = bool
  default     = false
}

variable "alb_group_name" {
  description = "The Ingress group both environments share (alb.ingress.kubernetes.io/group.name). Used to find the load balancer."
  type        = string
  default     = "counter"
}
