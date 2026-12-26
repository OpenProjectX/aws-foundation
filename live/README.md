# Management foundation

This root owns only the management S3 state bucket, its protections, the regional ACCOUNT external analyzer, and the existing organization and workload OU. Service integrations and enabled policy types remain independently managed. Leave existing policies, member accounts, and GitHub inspection credentials under their current owners. The account catalog at repository root is an offline test fixture.

## Inspect

Use a trusted operator workstation with OpenTofu 1.13.13, AWS CLI, jq and temporary AWS credentials. Set TF_VAR_account_id and TF_VAR_bucket privately. Run ./check.sh from this directory. It checks the caller, enables native S3 locking, validates the rendered bucket policy using IAM Access Analyzer, and returns exit 2 on drift. Never publish plan JSON, backend metadata, state or logs. The bucket name is available to the operator through the AWS S3 console. Do not use a public workflow for live state.

## Changes

Use a private working directory outside the checkout for plans. Save a plan with -out, review it and run ./validate-policies.sh against that file. Apply only that approved file, then repeat ./check.sh. Never apply a proposed replacement, account move, or fresh creation of an organization. Never destroy this root. Versioning retains superseded versions for 90 days. State billing includes historical versions and lock objects.

## Recovery

Stop concurrent jobs. Check the current state serial and lineage against the intended account and backend. For a lock conflict, identify the owner and verify the process has stopped before force-unlocking the exact ID. For corrupt state, save the current version privately, download and inspect the selected previous version, and restore under change control. Reconcile with a fresh read-only plan before allowing any apply. Keep the provider dependency lock file in Git. Never commit .terraform or state backups.

## Monitoring

List active findings with the AWS CLI accessanalyzer list-findings operation in us-east-1. Review the resource policy, federated principal, audience and repository subject. An external OIDC trust can be intentional. Do not suppress all findings for the provider. This analyzer covers supported resources of this account in this Region only. Internal, unused-access and paid custom checks are off.
