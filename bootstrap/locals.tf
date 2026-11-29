# Names and ARNs are built here instead of being read from resources. This keeps
# every policy fully known at plan time, so it can be reviewed and tested before
# anything is created.
locals {
  project = "portfolio-platform"

  iam_arn = "arn:aws:iam::${var.aws_account_id}"

  terraform_role_name = "portfolio-terraform"
  terraform_role_arn  = "${local.iam_arn}:role/${local.terraform_role_name}"

  boundary_name = "portfolio-workload-boundary"
  boundary_arn  = "${local.iam_arn}:policy/${local.boundary_name}"

  # Roles created by the Terraform role live under this path. The Terraform role
  # and the boundary do not, so it cannot manage them.
  workload_role_arns = "${local.iam_arn}:role/portfolio/*"

  production_deploy_role_arn = "${local.iam_arn}:role/${var.production_deploy_role_name}"
  production_bucket_arn      = "arn:aws:s3:::${var.production_bucket_name}"

  # Reserved for the ephemeral environments. It does not exist yet.
  previews_bucket_arn = "arn:aws:s3:::${local.project}-previews-${var.aws_account_id}"

  state_bucket_name = "${local.project}-tfstate-${var.aws_account_id}"
  state_bucket_arn  = "arn:aws:s3:::${local.state_bucket_name}"

  # States the Terraform role may use. "bootstrap" is left out on purpose: it
  # describes the role's own permissions.
  stacks           = ["previews", "production"]
  stack_state_arns = [for stack in local.stacks : "${local.state_bucket_arn}/${stack}/terraform.tfstate"]
  stack_lock_arns  = [for arn in local.stack_state_arns : "${arn}.tflock"]
}
