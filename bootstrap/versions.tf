terraform {
  # S3 native state locking (use_lockfile) is stable since 1.11.
  required_version = ">= 1.11.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.74"
    }
  }

  # The bucket name contains the account ID, so it is passed at init time.
  # See README.md for the first run, which uses a temporary local state.
  backend "s3" {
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
      Project   = local.project
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}
