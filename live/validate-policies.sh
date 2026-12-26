#!/usr/bin/env bash
# Validate the actual policy from a saved plan without publishing the plan.
set -euo pipefail
umask 077
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
tofu show -json "${1:?expected saved plan}" |
  jq -er '.planned_values.root_module.resources[] | select(.address=="aws_s3_bucket_policy.state") | .values.policy | select(type=="string")' >"$tmp"
aws accessanalyzer validate-policy --region us-east-1 --policy-type RESOURCE_POLICY \
  --validate-policy-resource-type AWS::S3::Bucket --policy-document "file://$tmp" |
  jq -e '.findings | map({findingType,issueCode}) | if length==0 then true else error(tostring) end'
