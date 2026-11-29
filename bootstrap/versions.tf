terraform {
  # S3 native state locking (use_lockfile) is stable since 1.11.
  required_version = ">= 1.11.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.74"
    }
  }

  # Backends cannot use locals: keep this name equal to local.state_bucket_name.
  # See README.md for the first run, which uses a temporary local state.
  backend "s3" {
    bucket       = "slopeit-s3-portfolio-tfstate-shared"
    key          = "bootstrap/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"

  # Fail before making any change if the credentials belong to another account.
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = {
      Organization = local.organization
      Project      = local.project
      Environment  = local.environment
      ManagedBy    = "terraform"
      Stack        = "bootstrap"
    }
  }
}
