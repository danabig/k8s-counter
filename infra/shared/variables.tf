# Inputs. Change one on the command line to see what "plan" says, e.g.
#   terraform plan -var node_count=1

variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "Name of the EKS cluster (also used for the VPC and roles)."
  type        = string
  default     = "counter"
}

variable "kubernetes_version" {
  description = "Kubernetes minor version. Keep it in EKS standard support: older versions cost 6x more per hour."
  type        = string
  default     = "1.37"
}

variable "node_count" {
  description = "How many worker nodes (EC2 instances) to run. 1 is enough to experiment; 2 shows pods spreading across nodes."
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 3
    error_message = "node_count must be between 1 and 3 (the node group's max size)."
  }
}

variable "node_instance_type" {
  description = "EC2 instance type for the nodes. t3.medium: 2 vCPU, 4 GiB, fits about 17 pods."
  type        = string
  default     = "t3.medium"
}

variable "node_capacity_type" {
  description = "ON_DEMAND, or SPOT for roughly half the price (AWS may take a spot node back with 2 minutes' notice, a good resilience lesson)."
  type        = string
  default     = "ON_DEMAND"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.node_capacity_type)
    error_message = "node_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "api_allowed_cidrs" {
  description = "Which IP ranges may reach the Kubernetes API (kubectl). Put your home IP here as x.x.x.x/32 to lock it down; GitHub Actions needs it open unless you list GitHub's ranges."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_audit_logs" {
  description = "Send the EKS control plane audit log (who ran which kubectl command) to CloudWatch. Cheap here, but noisy."
  type        = bool
  default     = false
}

variable "github_repo" {
  description = "owner/name of the GitHub repo whose Actions may deploy."
  type        = string
  default     = "danabig/k8s-counter"
}

variable "app_namespaces" {
  description = "The Kubernetes namespaces the app runs in. Fluent Bit ships their logs, and GitHub Actions may deploy into them."
  type        = list(string)
  default     = ["staging", "production"]
}
