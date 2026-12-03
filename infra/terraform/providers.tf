terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # State is stored REMOTELY in the S3 bucket created by infra/bootstrap.
  # The block is left empty on purpose ("partial configuration"): the bucket, key and
  # region come from envs/<env>.s3.tfbackend at init time, so dev and prod each get
  # their own state file from the same code:
  #   terraform init -backend-config=envs/dev.s3.tfbackend
  backend "s3" {}
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = "todo-app"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
