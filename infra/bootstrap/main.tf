# The S3 bucket that stores Terraform state for the dev and prod environments.
# Run once by hand; afterwards it rarely changes.

# 1. The bucket itself.
#    "aws_s3_bucket" is the resource TYPE; "tfstate" is OUR name for it inside Terraform.
#    Other resources refer to it as aws_s3_bucket.tfstate.<attribute>.
resource "aws_s3_bucket" "tfstate" {
  bucket = var.bucket_name

  # Safety catch: "terraform destroy" (or a change that would replace the bucket)
  # fails with an error instead of deleting every environment's state.
  lifecycle {
    prevent_destroy = true
  }
}

# 2. Versioning: S3 keeps every previous version of each state file.
#    If a state file is ever corrupted or wrongly overwritten, you can restore an older one.
resource "aws_s3_bucket_versioning" "tfstate" {
  # Referencing aws_s3_bucket.tfstate.id creates an IMPLICIT DEPENDENCY:
  # Terraform sees the reference and knows to create the bucket first.
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# 3. Encryption at rest. State files can contain secrets (passwords, keys),
#    so they are encrypted on disk with S3-managed keys (free).
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# 4. Block every form of public access. State must never be readable from the internet,
#    even if someone later adds a careless bucket policy or object ACL.
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true # reject requests that set public ACLs
  ignore_public_acls      = true # ignore any public ACLs that already exist
  block_public_policy     = true # reject bucket policies that grant public access
  restrict_public_buckets = true # only AWS services and the account itself can access it
}
