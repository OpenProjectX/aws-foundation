#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
[[ ${1:-} == plan || ${1:-} == apply ]] || exit 2
: "${PLATFORM_BUCKET:?}" "${TF_VAR_region:?}" "${TF_VAR_infrastructure_account:?}" "${TF_VAR_management_account:?}" "${TF_VAR_ami_id:?}" "${TF_VAR_instance_profile:?}"
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
exec 3>&1
if [[ ${GITHUB_ACTIONS:-} == true ]]; then
  exec >"$work/private.log" 2>&1
  trap 'echo "Failure at line $LINENO. Review the private deployment." >&3' ERR
fi
export TF_INPUT=0 TF_IN_AUTOMATION=true
tofu -chdir=compute init -lockfile=readonly -backend-config="bucket=$PLATFORM_BUCKET"
tofu -chdir=compute plan -lock-timeout=3m -out="$work/plan"
tofu -chdir=compute show -json "$work/plan" | jq -er '
  [.resource_changes[]? | select(.mode=="managed" and .change.actions!=["no-op"])] |
  if all(.[]; .change.actions==["create"])
  then "Planned additions: \(length)" else error("Only additions permitted") end' >&3
if [[ $1 == apply ]]; then
  tofu -chdir=compute apply "$work/plan"
  python3 deploy.py "$(tofu -chdir=compute output -raw node_id)"
  tofu -chdir=compute plan -detailed-exitcode
  echo "Node deployed and infrastructure drift check passed" >&3
fi
