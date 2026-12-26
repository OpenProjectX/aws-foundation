#!/usr/bin/env bash
# Trusted operator only. No apply on drift.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
: "${TF_VAR_bucket:?Set the foundation bucket}"
: "${TF_VAR_account_id:?Set expected management account}"
[[ "$TF_VAR_account_id" =~ ^[0-9]{12}$ ]]
[[ "$(aws sts get-caller-identity --query Account --output text)" == "$TF_VAR_account_id" ]]
tofu init -input=false -lockfile=readonly -backend-config="bucket=$TF_VAR_bucket" \
  -backend-config="allowed_account_ids=[\"$TF_VAR_account_id\"]"
tofu validate
tmp=$(mktemp -d)
trap 'rm -f "$tmp/plan" "$tmp/log"; rmdir "$tmp"' EXIT
rc=0
tofu plan -input=false -lock-timeout=60s -detailed-exitcode -out="$tmp/plan" >"$tmp/log" || rc=$?
if [[ $rc == 1 ]]; then exit 1; fi
./validate-policies.sh "$tmp/plan"
if [[ $rc != 0 ]]; then
  echo 'Drift detected. Inspect a new private plan before changing anything.' >&2
  exit "$rc"
fi
echo 'Verified zero drift.'
