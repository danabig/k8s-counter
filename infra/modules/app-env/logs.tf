# This environment's log group. Fluent Bit (infra/shared/logging.tf) writes
# every line from namespace <env> here, one log stream per pod.
resource "aws_cloudwatch_log_group" "app" {
  name              = "/counter/${var.env}"
  retention_in_days = var.log_retention_days
}

# Saved CloudWatch Logs Insights queries. Find them in the console under
# CloudWatch > Logs Insights > Saved queries. Fluent Bit puts the app's own
# JSON fields under "data", and Kubernetes details under "kubernetes".

resource "aws_cloudwatch_query_definition" "clicks_per_pod" {
  name            = "counter/${var.env}/clicks per pod (last hour)"
  log_group_names = [aws_cloudwatch_log_group.app.name]
  query_string    = <<-EOT
    filter data.msg = "counter incremented"
    | stats count(*) as clicks by data.pod
    | sort clicks desc
  EOT
}

resource "aws_cloudwatch_query_definition" "errors" {
  name            = "counter/${var.env}/errors and warnings"
  log_group_names = [aws_cloudwatch_log_group.app.name]
  query_string    = <<-EOT
    filter data.level in ["warning", "error"] or data.status >= 500
    | fields @timestamp, data.pod, data.msg, data.status, data.path, data.error
    | sort @timestamp desc
    | limit 50
  EOT
}

resource "aws_cloudwatch_query_definition" "slowest" {
  name            = "counter/${var.env}/slowest requests"
  log_group_names = [aws_cloudwatch_log_group.app.name]
  query_string    = <<-EOT
    filter data.msg = "request"
    | fields @timestamp, data.method, data.path, data.status, data.duration_ms, data.pod
    | sort data.duration_ms desc
    | limit 20
  EOT
}

resource "aws_cloudwatch_query_definition" "by_request_id" {
  name            = "counter/${var.env}/find a request id"
  log_group_names = [aws_cloudwatch_log_group.app.name]
  query_string    = <<-EOT
    filter data.request_id = "PASTE-ID-FROM-THE-PAGE"
    | fields @timestamp, data.pod, data.node, data.msg, data.status, data.count
  EOT
}
