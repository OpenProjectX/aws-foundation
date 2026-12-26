# Member bootstrap

These roots are staged. No member roles are implied by a successful mock test. The S3 backend stores bootstrap state under a separate management key per member. The AWS provider assumes OrganizationAccountAccessRole only inside that member. This is an operator task. Never allow a workload pipeline to assume that role.

1. Use an authorized, temporary **non-root** management session and set TF_VAR_bucket. Confirm the new account has no existing GitHub IAM OIDC provider. If it already has one, stop and decide ownership before adopting it.
2. Run `./change.sh dev plan` privately. Check account, exact numeric GitHub subject, ref, scope and five intended resources. The script checks live GitHub protections and validates the rendered policies with Access Analyzer. Reject any unknown change.
3. Have a second operator review the saved plan. Use `./change.sh dev apply APPROVED_SHA256` with the independently approved digest. This guards plan integrity, not approval identity. Restrict execution to authorized operators. Re-plan to confirm zero drift.
4. Test DEV before separately approving UAT and PROD. The plan role reads only one SSM parameter and its tags. Only dev-apply can write that marker. UAT and PROD stay read-only. No state access, deployment of compute, or IAM management is granted to these roles.

GitHub environment names are dev-plan, dev-apply, uat-plan, uat-apply, prod-plan and prod-apply. Each accepts only main. Apply requires a non-initiating reviewer. A workflow started by the sole reviewer cannot approve itself. Reviewers must be assigned by a repository administrator. Do not turn off review to unblock deployment.

Run offline checks with `tofu init -backend=false` in a fresh checkout and `tofu test`. With AWS credentials, `set -o pipefail; tofu test -verbose -json | python3 validate.py --test` validates all twelve fixture documents using the free standard API. Fixture checks never replace validation of the real plan.
