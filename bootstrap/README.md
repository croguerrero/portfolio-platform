# Bootstrap

Creates what the other Terraform stacks need. It is applied rarely, by an AWS identity that can manage IAM. It **cannot** be applied with the role it creates.

| Resource | Purpose |
|---|---|
| `slopeit-s3-portfolio-tfstate-shared` bucket | Private, encrypted and versioned storage for Terraform state, with S3 native locking |
| `slopeit-iam-portfolio-terraform-shared` role | Day-to-day Terraform changes, with MFA and sessions of up to one hour |
| `slopeit-iam-portfolio-boundary-shared` policy | Maximum permissions for every role that the Terraform role creates |

Names follow the [naming convention](../README.md#naming).

## What the Terraform role can do

- Use the `dev` and `prod` states, but not the `bootstrap` state.
- Change the versioning and lifecycle settings of the production bucket. It has no direct access to the website files.
- Change who can assume the production deployment role, but not that role's permissions.
- Create and manage roles under `/portfolio/`. Every new role must use the boundary, which only allows listing, publishing and removing files under `pr-*` in the previews bucket (`slopeit-s3-portfolio-dev`).
- Use S3 buckets only if they belong to this account. Bucket names are global, so another account could take a name that is not in use.

It cannot change its own permissions or trust policy, or the boundary. Later phases will add permissions when they need them.

**Remaining risks to check in every plan:**

- A wrong lifecycle rule on the production bucket could expire website files.
- Changing who can assume the production role could let another identity, including this one, publish to the website.

MFA only protects this role. It does not limit the operator's own access keys, so their permissions must be reduced separately.

## Check the code

These commands do not need AWS credentials:

```bash
cd bootstrap
terraform fmt -check -recursive ..
terraform init -backend=false -lockfile=readonly
terraform validate
terraform test
../scripts/scan-iac.sh # also needs Docker and jq
```

The last command runs Checkov on a plan created offline with placeholder values. It also fails if any of the required IAM checks did not run.

## First run

The state bucket does not exist yet, so the first run uses a temporary local state. Git ignores every file created in these steps.

1. Copy `terraform.tfvars.example` to `terraform.tfvars` and set both values.
2. Create `backend_override.tf`, which temporarily replaces the S3 backend:

   ```hcl
   terraform {
     backend "local" {}
   }
   ```

3. Create the plan, review it, and apply that exact plan:

   ```bash
   terraform init -reconfigure -lockfile=readonly
   terraform plan -out=tfplan
   terraform show tfplan
   terraform apply tfplan
   ```

4. Move the state to the new bucket:

   ```bash
   rm backend_override.tf
   terraform init -migrate-state -lockfile=readonly
   ```

5. Run `terraform plan`. It must report no changes. Only then delete `tfplan`, `terraform.tfstate` and `terraform.tfstate.backup`: local state files can contain sensitive data.

On another computer, set `terraform.tfvars` and run `terraform init -lockfile=readonly`.

## Use the role

Add a profile to `~/.aws/config`. The AWS CLI asks for the MFA code in the terminal:

```ini
[profile slopeit-portfolio-terraform]
role_arn       = arn:aws:iam::<account ID>:role/slopeit-iam-portfolio-terraform-shared
source_profile = default
mfa_serial     = arn:aws:iam::<account ID>:mfa/<device name>
region         = us-east-1
```

Terraform cannot ask for the MFA code, so get temporary credentials first. They are only set in the current terminal and expire after one hour at most:

```bash
eval "$(aws configure export-credentials --profile slopeit-portfolio-terraform --format env)"
aws sts get-caller-identity
```

The result must show `assumed-role/slopeit-iam-portfolio-terraform-shared`. Before working on `bootstrap/` again, open a new terminal or clear these credentials:

```bash
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_CREDENTIAL_EXPIRATION
```
