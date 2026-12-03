# Inputs to this config. Defaults are used unless you override them, e.g.
#   terraform apply -var="region=eu-west-1"

variable "region" {
  description = "AWS region where the state bucket is created"
  type        = string
  default     = "eu-north-1"
}

variable "bucket_name" {
  description = "Name of the S3 bucket for Terraform state. Must be unique across ALL AWS accounts, so it includes the account ID."
  type        = string
  default     = "todo-app-tfstate-740104998565"
}
