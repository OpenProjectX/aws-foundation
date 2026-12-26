#!/usr/bin/env bash
# Trusted management operator only. Never run this in a PR job.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
envname=${1:?dev, uat or prod}
case "$envname" in dev|uat|prod) ;; *) exit 2;; esac
mode=${2:?plan or apply}
[[ $mode == plan || $mode == apply ]]
: "${TF_VAR_bucket:?Management state bucket required}"
export AWS_REGION=us-east-1
caller=$(aws sts get-caller-identity)
management=$(aws organizations describe-organization --query Organization.MasterAccountId --output text)
jq -e --arg id "$management" '.Account==$id and (.Arn|endswith(":root")|not)' <<<"$caller" >/dev/null ||
  { echo 'Use a non-root management operator with authorized member access' >&2; exit 1; }
TF_VAR_account_id=$(aws organizations list-accounts --output json | jq -er --arg name "opx-$envname" \
  '[.Accounts[] | select(.Name==$name and .State=="ACTIVE")] | if length==1 then .[0].Id else error("missing or ambiguous account") end')
[[ $TF_VAR_account_id != "$management" ]]
repo=repos/OpenProjectX/aws-foundation
TF_VAR_subject=$(gh api "$repo/actions/oidc/customization/sub" | jq -er 'select(.use_immutable_subject and .use_default).sub_claim_prefix')
export TF_VAR_environment="$envname" TF_VAR_account_id TF_VAR_subject
for gate in plan apply; do
  path="$repo/environments/$envname-$gate"
  gh api "$path/deployment-branch-policies" | jq -e '.total_count==1 and .branch_policies[0].name=="main" and .branch_policies[0].type=="branch"' >/dev/null
  gh api "$path" | jq -e --arg gate "$gate" '.deployment_branch_policy.custom_branch_policies and
    ($gate=="plan" or (.can_admins_bypass==false and any(.protection_rules[]; .type=="required_reviewers" and .prevent_self_review and (.reviewers|length)>0)))' >/dev/null
done
dir="$HOME/.local/state/opx-member/$TF_VAR_account_id"
mkdir -p "$dir"
export TF_DATA_DIR="$dir/data"
plan="$dir/bootstrap.plan"
tofu init -input=false -lockfile=readonly -backend-config="bucket=$TF_VAR_bucket" \
  -backend-config="key=foundation/members/$TF_VAR_account_id/bootstrap.tfstate" \
  -backend-config="allowed_account_ids=[\"$management\"]"
if [[ $mode == plan ]]; then
  tofu plan -input=false -lock-timeout=60s -out="$plan"
fi
tofu show -json "$plan" | jq -e --arg id "$TF_VAR_account_id" --arg env "$envname" --arg prefix "$TF_VAR_subject" '
  .variables.account_id.value==$id and .variables.environment.value==$env and .variables.subject.value==$prefix and
  all(.resource_changes[]; (.change.actions==["create"] or .change.actions==["no-op"]))' >/dev/null
tofu show -json "$plan" | python3 validate.py
digest=$(sha256sum "$plan" | cut -d" " -f1)
if [[ $mode == plan ]]; then
  echo "Review the plan privately. SHA256 $digest"
else
  [[ "$digest" == "${3:?Pass the independently approved SHA256}" ]]
  tofu apply -input=false -lock-timeout=60s "$plan"
fi
