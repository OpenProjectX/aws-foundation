# OpenProjectX AWS foundation

The catalog records existing workloads. OpenTofu checks naming and environment coverage without adopting or provisioning accounts. Run `make check` with OpenTofu 1.13.13. The CI job receives no AWS credentials.

## Live verification

Run **Verify AWS organization** on main. The job uses a 15-minute AWS OIDC session without checking out code. Configure MANAGEMENT_ACCOUNT, ORGANIZATION_ID and WORKLOAD_OU as repository secrets. The trust and two read permissions live in [aws-identity](https://github.com/OpenProjectX/aws-identity). Never add apply permissions to this role.

## Ownership and changes

| Area | Owner | Rule |
|---|---|---|
| Account catalog and organization | Platform | No automatic close or move on catalog changes |
| IAM and recovery | Security | Independently test emergency sign-in before Keycloak |
| Workloads | Application team | Separate state and execution role per environment |
| State backend | Platform | Encryption, versioning, locking and separate access before first apply |

## Decision 001 · Preserve the current hierarchy

DEV, UAT and PROD share the OpenProjectX OU. Policies aimed at this OU affect all three. Test new controls on an isolated OU before rollout. Keep workloads outside the management account.

## Decision 002 · Defer live infrastructure

No managed resources, remote backend, or account factory are activated here. Before adoption select the Control Tower home Region, model Config and log delivery costs, choose one owner per resource and review a zero-change import plan. Keep durable audit logging and tested recovery as production prerequisites.

## Change procedure

Use a branch and a reviewed PR. Pin Actions by commit. Review the plan against the expected account, reject replacements by default, and keep plans and state out of public artifacts. Use a separate trusted deployment job only after independent approval is enforceable. Roll back catalog changes by reverting the PR. For compromised federation remove the IAM trust, revoke sessions and inspect CloudTrail.
