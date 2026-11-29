output "state_bucket_name" {
  description = "Bucket for the Terraform state."
  value       = aws_s3_bucket.state.bucket
}

output "terraform_role_arn" {
  description = "Role to assume with MFA for Terraform changes."
  value       = aws_iam_role.terraform.arn
}

output "workload_boundary_arn" {
  description = "Permissions boundary required on every role the Terraform role creates."
  value       = aws_iam_policy.workload_boundary.arn
}
