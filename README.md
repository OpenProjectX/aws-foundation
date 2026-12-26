# OpenProjectX AWS foundation

| Root | Responsibility | Execution |
|---|---|---|
| Repository root | Validate the workload catalog | Resource-free CI |
| [live](live) | Management state, organization, workload OU and external access analyzer | Trusted private workstation |
| [member](member) | Staged scoped OIDC roles per environment | Non-root operator after review |

Run `make check` with OpenTofu 1.13.13. CI initializes providers with backends disabled, validates configuration and runs mocked plans. The credential-free validation job never reads real state. Use a clean checkout when checking untrusted branches.

The separate **Verify AWS organization** job uses a 15-minute GitHub OIDC session. The role has two Organizations reads, no state access. The bootstrap source is in [aws-identity](https://github.com/OpenProjectX/aws-identity). The separate **Verify member** job is intended for use after member bootstrap.

## Architecture decisions

1. Keep DEV, UAT and PROD in the existing OpenProjectX OU. Review every policy against all three environments before attachment. The existing organization SCPs remain separately managed.
2. Use regional S3 Standard with versioning and native lockfiles. Keep management state private. Plans, credentials, backend caches and state are excluded from Git. A GitHub Actions cache is never a state backend.
3. Defer Control Tower until the home Region, audit ownership and costs are reviewed. Avoid managing service integrations and enabled policy types from two systems. Use a separate audit retention policy before production.
4. Protect privileged changes with separate operator credentials and review. Root cannot assume the member access role. Do not use permanent IAM keys to work around this. Reserve production write grants for a separately reviewed workload.
