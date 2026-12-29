#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
[[ ${1:-} == plan || ${1:-} == apply ]] || exit 2
: "${BUCKET:?}" "${TF_VAR_management_account:?}" "${TF_VAR_organization_id:?}" "${TF_VAR_emails:?}"
export TF_IN_AUTOMATION=true TF_INPUT=0
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
# Keep state identifiers, mail addresses, provider diagnostics and plan files off public logs.
exec 3>&1
if [[ ${GITHUB_ACTIONS:-} == true ]]; then
  exec >"$work/log" 2>&1
  trap 'echo "OpenTofu failed at line $LINENO. Reproduce on a trusted workstation." >&3' ERR
fi
tofu init -reconfigure -lockfile=readonly -backend-config="bucket=$BUCKET"
tofu plan -parallelism=1 -lock-timeout=3m -out="$work/plan"
tofu show -json "$work/plan" | jq -er '
  [.resource_changes[]? | select(.mode=="managed" and .change.actions!=["no-op"])] |
  if all(.[]; (.change.actions==["create"]) and
     (.type=="aws_organizations_account" or .type=="aws_organizations_organizational_unit"))
  then "Planned creations: \(length)" else error("Only new accounts and OUs are allowed") end' >&3
if [[ $1 == apply ]]; then
  tofu apply -parallelism=1 -lock-timeout=3m "$work/plan"
  tofu plan -lock-timeout=3m -parallelism=1 -detailed-exitcode
  echo 'Applied and verified zero drift.' >&3
fi
