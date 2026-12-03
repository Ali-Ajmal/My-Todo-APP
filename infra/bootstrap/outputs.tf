# Values printed after "terraform apply" (and any time with "terraform output").
# The next step's backend config needs this bucket name and region.

output "state_bucket_name" {
  description = "S3 bucket that holds Terraform state for dev and prod"
  value       = aws_s3_bucket.tfstate.bucket
}

output "state_bucket_region" {
  description = "Region of the state bucket"
  value       = var.region
}
