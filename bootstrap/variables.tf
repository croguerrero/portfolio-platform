variable "aws_account_id" {
  description = "AWS account to manage. Set it in terraform.tfvars, which is not committed."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "The AWS account ID must have exactly 12 digits."
  }
}

variable "operator_user_name" {
  description = "IAM user allowed to assume the Terraform role with MFA."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.operator_user_name))
    error_message = "Enter one IAM user name, without a path or wildcards."
  }
}

variable "production_bucket_name" {
  description = "Existing bucket that serves the website."
  type        = string
  default     = "slopeit-bucket-webpage-prod"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.production_bucket_name))
    error_message = "Enter one bucket name, without wildcards."
  }
}

variable "production_deploy_role_name" {
  description = "Existing role that GitHub Actions uses to publish the website."
  type        = string
  default     = "GitHubPersonalWebDeploy"

  validation {
    condition     = can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.production_deploy_role_name))
    error_message = "Enter one IAM role name, without a path or wildcards."
  }
}
