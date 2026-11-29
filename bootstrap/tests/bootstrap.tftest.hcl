# These tests use a mock provider: they need no AWS credentials and create nothing.
mock_provider "aws" {}

variables {
  aws_account_id     = "123456789012"
  operator_user_name = "operator"
}

run "terraform_role_requires_recent_mfa" {
  command = plan

  assert {
    condition     = length(jsondecode(aws_iam_role.terraform.assume_role_policy).Statement) == 1
    error_message = "The trust policy must have a single statement."
  }

  assert {
    condition     = jsondecode(aws_iam_role.terraform.assume_role_policy).Statement[0].Principal.AWS == "arn:aws:iam::123456789012:user/operator"
    error_message = "Only the operator may assume the role."
  }

  assert {
    condition     = jsondecode(aws_iam_role.terraform.assume_role_policy).Statement[0].Condition.Bool["aws:MultiFactorAuthPresent"] == "true"
    error_message = "The role must require MFA."
  }

  assert {
    condition     = tonumber(jsondecode(aws_iam_role.terraform.assume_role_policy).Statement[0].Condition.NumericLessThan["aws:MultiFactorAuthAge"]) <= 3600
    error_message = "The MFA code must be recent."
  }

  assert {
    condition     = aws_iam_role.terraform.max_session_duration == 3600
    error_message = "Sessions must last one hour at most."
  }
}

run "terraform_role_cannot_escalate" {
  command = plan

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.terraform.policy).Statement :
      !contains(flatten([s.Resource]), "*") && alltrue([for a in flatten([s.Action]) : !strcontains(a, "*")])
      if s.Effect == "Allow"
    ])
    error_message = "Allow statements must not use wildcard actions or the \"*\" resource."
  }

  assert {
    condition = length(setintersection(
      toset(flatten([for s in jsondecode(aws_iam_role_policy.terraform.policy).Statement : flatten([s.Action]) if s.Effect == "Allow"])),
      toset([
        "iam:AttachRolePolicy",
        "iam:CreatePolicy",
        "iam:CreatePolicyVersion",
        "iam:DeleteRolePermissionsBoundary",
        "iam:PassRole",
        "iam:PutRolePermissionsBoundary",
        "iam:SetDefaultPolicyVersion",
        "sts:AssumeRole",
      ])
    )) == 0
    error_message = "The role must not be able to escalate its permissions."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.terraform.policy).Statement :
      try(s.Condition.StringEquals["iam:PermissionsBoundary"], "") == "arn:aws:iam::123456789012:policy/portfolio-workload-boundary"
      && flatten([s.Resource]) == ["arn:aws:iam::123456789012:role/portfolio/*"]
      if s.Effect == "Allow" && length(setintersection(toset(flatten([s.Action])), toset(["iam:CreateRole", "iam:PutRolePolicy", "iam:DeleteRolePolicy"]))) > 0
    ])
    error_message = "Roles may only be created or given permissions under /portfolio/ and with the boundary."
  }

  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role_policy.terraform.policy).Statement :
      s.Effect == "Deny" && s.Action == "iam:*" && toset(flatten([s.Resource])) == toset([
        "arn:aws:iam::123456789012:policy/portfolio-workload-boundary",
        "arn:aws:iam::123456789012:role/portfolio-terraform",
      ])
    ])
    error_message = "The role must be denied any change to itself and its boundary."
  }

  assert {
    condition = anytrue([
      for s in jsondecode(aws_iam_role_policy.terraform.policy).Statement :
      s.Effect == "Deny" && s.Action == "s3:*" && s.Resource == "arn:aws:s3:::portfolio-platform-tfstate-123456789012/bootstrap/*"
    ])
    error_message = "The role must be denied access to the bootstrap state."
  }
}

run "boundary_only_allows_preview_files" {
  command = plan

  assert {
    condition = toset(flatten([
      for s in jsondecode(aws_iam_policy.workload_boundary.policy).Statement : flatten([s.Action])
    ])) == toset(["s3:DeleteObject", "s3:ListBucket", "s3:PutObject"])
    error_message = "The boundary must only allow listing, publishing and removing previews."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_policy.workload_boundary.policy).Statement :
      startswith(s.Resource, "arn:aws:s3:::portfolio-platform-previews-123456789012")
      && s.Condition.StringEquals["aws:ResourceAccount"] == "123456789012"
    ])
    error_message = "The boundary must only cover the previews bucket in this account."
  }
}

run "state_bucket_is_private_and_recoverable" {
  command = plan

  assert {
    condition     = aws_s3_bucket.state.bucket == "portfolio-platform-tfstate-123456789012"
    error_message = "Unexpected state bucket name."
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.state.block_public_acls,
      aws_s3_bucket_public_access_block.state.block_public_policy,
      aws_s3_bucket_public_access_block.state.ignore_public_acls,
      aws_s3_bucket_public_access_block.state.restrict_public_buckets,
    ])
    error_message = "The state bucket must block all public access."
  }

  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "The state bucket must keep old versions."
  }

  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.state.policy).Statement :
      s.Effect == "Deny" && s.Condition.Bool["aws:SecureTransport"] == "false"
    ])
    error_message = "The state bucket must reject connections without TLS."
  }
}

run "rejects_an_invalid_account_id" {
  command = plan

  variables {
    aws_account_id = "1234"
  }

  expect_failures = [var.aws_account_id]
}

run "rejects_a_wildcard_operator" {
  command = plan

  variables {
    operator_user_name = "*"
  }

  expect_failures = [var.operator_user_name]
}
