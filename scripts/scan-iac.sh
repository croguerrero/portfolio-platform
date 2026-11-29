#!/usr/bin/env bash
# Scan a Terraform stack with Checkov. Needs Terraform, Docker and jq, but no AWS
# credentials.
#
# Usage: scripts/scan-iac.sh [stack directory]   (default: bootstrap)
#
# This scans a plan instead of the source code. Checkov does not run Terraform:
# when it cannot rebuild a policy made with jsonencode() and locals, it skips its
# IAM checks and still passes. In a plan, Terraform has already resolved the
# policies. The plan is created offline with placeholder values and only works for
# stacks that do not read anything from AWS.
set -euo pipefail

CHECKOV_IMAGE="bridgecrew/checkov:3.4.11@sha256:68da9ede242807850ab346b533dc1e4d2b00e15a9e6b4b595654d39c7f2e2566"

# Checks that must run on every IAM policy: privilege escalation, credentials
# exposure, data exfiltration, permissions management, write access and "*".
REQUIRED_IAM_CHECKS='["CKV_AWS_286","CKV_AWS_287","CKV_AWS_288","CKV_AWS_289","CKV_AWS_290","CKV_AWS_355"]'

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
stack="$(cd "${1:-$repo/bootstrap}" && pwd)"

# Work on a copy, without local settings, state or overrides.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
chmod 755 "$work" # It has no private data, and the container must be able to read it.
cp "$stack"/*.tf "$stack/.terraform.lock.hcl" "$work/"
rm -f "$work"/override.tf "$work"/*_override.tf

cat > "$work/offline_override.tf" <<'EOF'
terraform {
  backend "local" {}
}

provider "aws" {
  access_key                  = "offline"
  secret_key                  = "offline"
  allowed_account_ids         = null
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}
EOF

# Never use real credentials, even if this computer has them.
unset AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_EC2_METADATA_DISABLED=true
export TF_VAR_aws_account_id=123456789012 TF_VAR_operator_user_name=operator

(
  cd "$work"
  terraform init -input=false -lockfile=readonly -no-color > init.log || { cat init.log; exit 1; }
  terraform plan -input=false -no-color -out=offline.tfplan > plan.log || { cat plan.log; exit 1; }
  terraform show -json offline.tfplan > plan.json
)

# --repo-root-for-plan-enrichment applies the checkov:skip comments in the code.
status=0
docker run --rm --mount "type=bind,source=$work,target=/src,readonly" "$CHECKOV_IMAGE" \
  --file /src/plan.json --framework terraform_plan --repo-root-for-plan-enrichment /src \
  --skip-download --output json > "$work/report.json" || status=$?

# jq accepts empty input, so check that there is a report before reading it.
if ! jq -e '.check_type == "terraform_plan" and (.results.passed_checks | length > 0)' \
    "$work/report.json" > /dev/null 2>&1; then
  echo "Checkov did not produce a valid report (exit code ${status})." >&2
  exit 1
fi

jq -r '
  "Passed: \(.summary.passed), failed: \(.summary.failed), skipped: \(.summary.skipped), parsing errors: \(.summary.parsing_errors)",
  (.results.failed_checks[] | "FAILED  \(.check_id) \(.resource): \(.check_name)"),
  (.results.skipped_checks[] | "skipped \(.check_id) \(.resource): \(.check_result.suppress_comment)")
' "$work/report.json"

# Fail if any policy was not really checked, so a skipped check cannot look like a pass.
missing="$(jq -r --argjson required "$REQUIRED_IAM_CHECKS" --slurpfile plan "$work/plan.json" '
  [.results.passed_checks[], .results.failed_checks[], .results.skipped_checks[]] as $done
  | [$plan[0].resource_changes[]
      | select(.type | IN("aws_iam_policy", "aws_iam_role_policy")) | .address] as $policies
  | if ($policies | length) == 0 then "no IAM policies found in the plan"
    else $policies[] as $policy | $required[] as $check
      | select(any($done[]; .resource == $policy and .check_id == $check) | not)
      | "\($check) did not run on \($policy)"
    end
' "$work/report.json")"

if [[ -n "$missing" ]]; then
  echo "Incomplete scan:" >&2
  echo "$missing" >&2
  exit 1
fi
echo "All required IAM checks ran on every policy."

exit "$status"
