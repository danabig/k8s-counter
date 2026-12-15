output "state_bucket" {
  description = "The S3 bucket that holds every other folder's state."
  value       = aws_s3_bucket.state.bucket
}

# The other folders read the bucket name from infra/backend.hcl, because a
# "backend" block cannot use variables. Create that file with:
#   terraform output -raw backend_hcl > ../backend.hcl
output "backend_hcl" {
  description = "Contents for infra/backend.hcl."
  value       = <<-EOT
    bucket       = "${aws_s3_bucket.state.bucket}"
    region       = "${var.region}"
    use_lockfile = true
    encrypt      = true
  EOT
}
