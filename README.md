# AWS organization account provisioning

The account catalog describes the infrastructure account under Infrastructure and the application accounts under Workloads. The organization and management account already exist. Closed accounts stay outside this state. The account pipeline creates no application resources.

## Deployment

1. Review catalog changes on a pull request. The shared Jenkinsfile Runner job runs `make check` without AWS credentials. Never commit root email addresses or state.
2. Set the protected account-factory environment secret ACCOUNT_EMAILS to a JSON map from each environment name to a unique monitored address. Confirm recovery mail works before apply.
3. Dispatch **Provision AWS accounts** on main with plan. Review the catalog diff and expected creation count. Apply builds a fresh plan, checks the allowed operations and applies that exact file. Both operations require environment approval. A single operator can approve their deployment in this environment. Branch review is independent.
4. Expect two OUs and one account per new environment on first apply. The job checks for drift after applying. Public logs contain only counts and status. Never upload state, logs or plans as artifacts.

## Bootstrap and recovery

From a trusted workstation, set TF_VAR_management_account, TF_VAR_organization_id and BUCKET (foundation- followed by 24 random hexadecimal characters). Configure short-lived management credentials. Create a GitHub environment named account-factory with required reviewers and only the main branch allowed. Run `uv run --with 'boto3[crt]' python accounts/bootstrap.py` for validation. Repeat with INSTALL=yes to configure the encrypted versioned bucket, GitHub provider and AccountFactory role. Keep the bucket name in ACCOUNT_STATE_BUCKET in that environment. Set MANAGEMENT_ACCOUNT and ORGANIZATION_ID as repository secrets.

The bootstrap identity controls the role and backend. The deployment role can create accounts and OUs, tag resources, move accounts and write the accounts state. It cannot close accounts, assume member roles or edit IAM. Restrict changes to all main workflows. The plan job also uses this role.

For private troubleshooting use the same variables plus TF_VAR_emails and run `accounts/run.sh plan`. Stop concurrent runs first. After interruption check AWS Organizations creation requests and existing accounts before retrying. Import any successfully created resource missing from state by ID. Never unlock an active run. The S3 key is accounts/terraform.tfstate. Keep bucket versioning and the native lock enabled.

Account creation does not configure workforce access, workload deployments, logging or production controls. Establish those separately before hosting workloads.

The [shared identity pilot](platform/README.md) has its own environment and workflow.
