variable "region" {
  description = "AWS region for everything in this project."
  type        = string
  default     = "us-east-1"
}

variable "alert_email" {
  description = "Where budget alerts are sent."
  type        = string
}

variable "create_budget" {
  description = "Set to false if you already made a budget in the console."
  type        = bool
  default     = true
}

variable "monthly_budget_usd" {
  description = "Monthly budget. Alerts fire at 40% and 100% of it (and on forecast)."
  type        = number
  default     = 50
}
