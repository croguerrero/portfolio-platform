# Names follow <organization>-<service>-<project>[-<component>]-<environment>.
# See "Naming" in the main README.
#
# Names and ARNs are built here instead of being read from resources. This keeps
# every policy fully known at plan time, so it can be reviewed and tested before
# anything is created.
locals {
  organization = "slopeit"
  project      = "portfolio"
  environment  = "shared" # This stack supports every environment.

  state_bucket_name    = "${local.organization}-s3-${local.project}-tfstate-${local.environment}"
  terraform_role_name  = "${local.organization}-iam-${local.project}-terraform-${local.environment}"
  boundary_name        = "${local.organization}-iam-${local.project}-boundary-${local.environment}"
  previews_bucket_name = "${local.organization}-s3-${local.project}-dev" # Reserved for the previews; it does not exist yet.

  iam_arn            = "arn:aws:iam::${var.aws_account_id}"
  terraform_role_arn = "${local.iam_arn}:role/${local.terraform_role_name}"
  boundary_arn       = "${local.iam_arn}:policy/${local.boundary_name}"

  # Roles created by the Terraform role live under this path. The Terraform role
  # and the boundary do not, so it cannot manage them.
  workload_role_arns = "${local.iam_arn}:role/${local.project}/*"

  production_deploy_role_arn = "${local.iam_arn}:role/${var.production_deploy_role_name}"
  production_bucket_arn      = "arn:aws:s3:::${var.production_bucket_name}"
  previews_bucket_arn        = "arn:aws:s3:::${local.previews_bucket_name}"
  state_bucket_arn           = "arn:aws:s3:::${local.state_bucket_name}"

  # States the Terraform role may use, one per environment. "bootstrap" is left
  # out on purpose: it describes the role's own permissions.
  stacks           = ["dev", "prod"]
  stack_state_arns = [for stack in local.stacks : "${local.state_bucket_arn}/${stack}/terraform.tfstate"]
  stack_lock_arns  = [for arn in local.stack_state_arns : "${arn}.tflock"]

  # S3 names are global and these are public. This condition stops the roles from
  # using a bucket with the same name in another account.
  only_this_account = { "aws:ResourceAccount" = var.aws_account_id }
}
