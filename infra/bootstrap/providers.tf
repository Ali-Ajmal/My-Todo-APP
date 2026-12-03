# Which Terraform and which provider plugins this config needs.
# A "provider" is the plugin that knows how to talk to one platform's API (here: AWS).
terraform {
  # Terraform 1.10+ is needed later for S3's built-in state locking (use_lockfile).
  required_version = ">= 1.10"

  required_providers {
    aws = {
      # "~> 6.0" = any 6.x version, never 7.0 (major versions can break your code).
      # The exact version picked is recorded in .terraform.lock.hcl, which you commit.
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # No "backend" block here on purpose: this config keeps its state LOCALLY
  # (terraform.tfstate in this folder). It creates the bucket that every other
  # config stores its state in, so it can't store its own state there.
}

provider "aws" {
  region = var.region

  # Tags added to every resource this config creates. In the AWS Console you can
  # filter by ManagedBy=terraform to tell code-built resources from hand-made ones.
  default_tags {
    tags = {
      Project   = "todo-app"
      ManagedBy = "terraform"
      Component = "bootstrap"
    }
  }
}
