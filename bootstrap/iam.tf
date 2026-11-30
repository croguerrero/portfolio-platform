# Maximum permissions of any role created by the Terraform role. A boundary does
# not grant access: each role still needs its own policy. Widen it here, through
# a reviewed change, when a new phase needs more.
resource "aws_iam_policy" "workload_boundary" {
  name        = local.boundary_name
  description = "Maximum permissions for roles created by ${local.terraform_role_name}."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListPreviews"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.previews_bucket_arn
        Condition = {
          StringLike   = { "s3:prefix" = "pr-*" }
          StringEquals = local.only_this_account
        }
      },
      {
        Sid      = "PublishAndRemovePreviews"
        Effect   = "Allow"
        Action   = ["s3:DeleteObject", "s3:PutObject"]
        Resource = "${local.previews_bucket_arn}/pr-*"
        Condition = {
          StringEquals = local.only_this_account
        }
      },
    ]
  })
}

# Role for day-to-day Terraform changes. It can only be assumed with a recent MFA
# code, and its sessions last one hour at most.
resource "aws_iam_role" "terraform" {
  name                 = local.terraform_role_name
  description          = "Manages the ${local.project} infrastructure with Terraform. Requires MFA."
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "OperatorWithMfa"
      Effect    = "Allow"
      Principal = { AWS = "${local.iam_arn}:user/${var.operator_user_name}" }
      Action    = "sts:AssumeRole"
      Condition = {
        Bool            = { "aws:MultiFactorAuthPresent" = "true" }
        NumericLessThan = { "aws:MultiFactorAuthAge" = "3600" }
      }
    }]
  })
}

resource "aws_iam_role_policy" "terraform" {
  name = local.terraform_role_name
  role = aws_iam_role.terraform.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Terraform state, except the bootstrap state.
      {
        Sid       = "ListState"
        Effect    = "Allow"
        Action    = "s3:ListBucket"
        Resource  = local.state_bucket_arn
        Condition = { StringEquals = local.only_this_account }
      },
      {
        Sid       = "UseStackStates"
        Effect    = "Allow"
        Action    = ["s3:GetObject", "s3:PutObject"]
        Resource  = local.stack_state_arns
        Condition = { StringEquals = local.only_this_account }
      },
      {
        Sid       = "LockStackStates"
        Effect    = "Allow"
        Action    = ["s3:DeleteObject", "s3:GetObject", "s3:PutObject"]
        Resource  = local.stack_lock_arns
        Condition = { StringEquals = local.only_this_account }
      },

      # Production bucket: versioning and lifecycle settings only, never its files.
      # A wrong lifecycle rule can still expire files, so review those plans closely.
      {
        Sid    = "ManageProductionVersioning"
        Effect = "Allow"
        Action = [
          "s3:GetBucketVersioning",
          "s3:GetLifecycleConfiguration",
          "s3:PutBucketVersioning",
          "s3:PutLifecycleConfiguration",
        ]
        Resource  = local.production_bucket_arn
        Condition = { StringEquals = local.only_this_account }
      },

      # Roles: read the project's roles, and change who can assume the production
      # role (needed to move it to a GitHub environment) but not what it can do.
      {
        Sid    = "ReadProjectRoles"
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:GetRolePolicy",
          "iam:ListAttachedRolePolicies",
          "iam:ListInstanceProfilesForRole",
          "iam:ListRolePolicies",
          "iam:ListRoleTags",
        ]
        Resource = [local.production_deploy_role_arn, local.workload_role_arns]
      },
      {
        Sid      = "ChangeProductionRoleTrust"
        Effect   = "Allow"
        Action   = "iam:UpdateAssumeRolePolicy"
        Resource = local.production_deploy_role_arn
      },

      # New roles must use the boundary. Nothing here can remove or replace it.
      {
        Sid      = "CreateAndEditBoundedRoles"
        Effect   = "Allow"
        Action   = ["iam:CreateRole", "iam:DeleteRolePolicy", "iam:PutRolePolicy"]
        Resource = local.workload_role_arns
        Condition = {
          StringEquals = { "iam:PermissionsBoundary" = local.boundary_arn }
        }
      },
      {
        # These actions do not support the iam:PermissionsBoundary condition.
        Sid    = "MaintainWorkloadRoles"
        Effect = "Allow"
        Action = [
          "iam:DeleteRole",
          "iam:TagRole",
          "iam:UntagRole",
          "iam:UpdateAssumeRolePolicy",
          "iam:UpdateRole",
        ]
        Resource = local.workload_role_arns
      },

      # Safety net in case a later change grants too much by mistake.
      {
        Sid      = "DenyChangesToOwnLimits"
        Effect   = "Deny"
        Action   = "iam:*"
        Resource = [local.boundary_arn, local.terraform_role_arn]
      },
      {
        Sid      = "DenyBootstrapState"
        Effect   = "Deny"
        Action   = "s3:*"
        Resource = "${local.state_bucket_arn}/bootstrap/*"
      },
    ]
  })
}
