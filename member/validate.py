"""Validate rendered IAM documents. Pass saved-plan JSON as a file, or test JSON lines."""
import json
import subprocess
import sys

def validate(resource):
    role = resource["type"] == "aws_iam_role"
    policy = resource["values"]["assume_role_policy" if role else "policy"]
    command = ["aws", "accessanalyzer", "validate-policy", "--region", "us-east-1",
               "--output", "json", "--policy-document", policy]
    if role:
        command.extend(["--policy-type", "RESOURCE_POLICY", "--validate-policy-resource-type",
                        "AWS::IAM::AssumeRolePolicyDocument"])
    else:
        command.extend(["--policy-type", "IDENTITY_POLICY"])
    findings = json.loads(subprocess.check_output(command))["findings"]
    for finding in findings:
        # AWS emits this advisory for the single-valued OIDC audience claim.
        if role and finding["findingType"] == "SUGGESTION" and finding["issueCode"] == "CONFIRM_AUDIENCE_CLAIM_TYPE":
            continue
        raise ValueError((finding["issueCode"], finding["findingType"],finding["findingDetails"]))

def check(plan):
    docs = [r for r in plan["planned_values"]["root_module"]["resources"]
            if r["type"] in ("aws_iam_role", "aws_iam_role_policy")]
    if len(docs) != 4:
        raise ValueError("Expected exactly four policies")
    for item in docs:
        validate(item)
    print("Validated four IAM documents", flush=True)

if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] == "--test":
        plans = [event["test_plan"] for event in map(json.loads, sys.stdin) if "test_plan" in event]
        if len(plans) != 3:
            raise ValueError("Missing test plans")
        for plan in plans:
            check(plan)
    else:
        check(json.load(sys.stdin))
