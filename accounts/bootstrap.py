"""One-time, trusted workstation bootstrap. Requires boto3[crt] and gh."""
import json
import os
import re
import subprocess

import boto3

repo = "OpenProjectX/aws-foundation"
account = os.environ["TF_VAR_management_account"]
org = os.environ["TF_VAR_organization_id"]
bucket = os.environ["BUCKET"]
if not re.fullmatch(r"foundation-[a-f0-9]{24}", bucket):
    raise ValueError("Expected foundation- followed by 24 hex characters")
session = boto3.Session(region_name="us-east-1")
if session.client("sts").get_caller_identity()["Account"] != account:
    raise RuntimeError("Wrong account")
if session.client("organizations").describe_organization()["Organization"]["Id"] != org:
    raise RuntimeError("Wrong organization")
iam = session.client("iam")
s3 = session.client("s3")
analyzer = session.client("accessanalyzer")


def github(path, body=None):
    cmd = ["gh", "api", f"repos/{repo}/{path}"]
    if body is not None:
        cmd += ["--method", "PUT", "--input", "-"]
    return json.loads(subprocess.check_output(cmd, input=json.dumps(body).encode() if body else None))


def validated(statements, kind=None):
    document = json.dumps({"Version": "2012-10-17", "Statement": statements})
    args = {"policyDocument": document, "policyType": "RESOURCE_POLICY" if kind else "IDENTITY_POLICY"}
    if kind:
        args["validatePolicyResourceType"] = kind
    for page in analyzer.get_paginator("validate_policy").paginate(**args):
        for finding in page["findings"]:
            if finding["findingType"] == "SUGGESTION" and finding["issueCode"] == "CONFIRM_AUDIENCE_CLAIM_TYPE":
                continue
            raise RuntimeError(finding)
    return document


def allow(actions, resources):
    return {"Effect": "Allow", "Action": actions, "Resource": resources}


host = "token.actions.githubusercontent.com"
provider = f"arn:aws:iam::{account}:oidc-provider/{host}"
oidc = github("actions/oidc/customization/sub")
prefix = oidc["sub_claim_prefix"]
if not (oidc["use_default"] and oidc["use_immutable_subject"] and
        re.fullmatch(r"repo:OpenProjectX@[0-9]+/aws-foundation@[0-9]+", prefix)):
    raise RuntimeError("Unexpected GitHub OIDC subject")
trust = validated([{
    "Effect": "Allow", "Principal": {"Federated": provider},
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {"StringEquals": {host + ":aud": "sts.amazonaws.com",
                                   host + ":ref": "refs/heads/main",
                                   host + ":sub": prefix + ":environment:account-factory"}}
}], "AWS::IAM::AssumeRolePolicyDocument")
arn = "arn:aws:s3:::" + bucket
state = arn + "/accounts/terraform.tfstate"
tls = validated([{
    "Effect": "Deny", "Principal": "*", "Action": "s3:*", "Resource": [arn, arn + "/*"],
    "Condition": {"Bool": {"aws:SecureTransport": "false"}}
}], "AWS::S3::Bucket")
policy = validated([
    allow(["s3:ListBucket", "s3:GetBucketLocation"], arn),
    allow(["s3:GetObject", "s3:PutObject"], [state, state + ".tflock"]),
    allow("s3:DeleteObject", state + ".tflock"),
    allow(["organizations:" + op for op in (
        "DescribeOrganization", "ListRoots", "ListAccounts", "ListAWSServiceAccessForOrganization",
        "ListDelegatedAdministrators", "ListAccountsForParent", "ListParents", "ListChildren",
        "ListTagsForResource", "DescribeAccount", "DescribeOrganizationalUnit",
        "ListOrganizationalUnitsForParent", "DescribeCreateAccountStatus", "ListCreateAccountStatus",
        "CreateAccount", "CreateOrganizationalUnit", "TagResource", "MoveAccount")], "*")
])
print("Validated three policies")
if os.environ.get("INSTALL") != "yes":
    raise SystemExit
env = "environments/account-factory"
protected = github(env)
rules = github(env + "/deployment-branch-policies")["branch_policies"]
if (protected["deployment_branch_policy"] != {"protected_branches": False, "custom_branch_policies": True}
        or [(p["type"], p["name"]) for p in rules] != [("branch", "main")]
        or not any(r["type"] == "required_reviewers" for r in protected["protection_rules"])):
    raise RuntimeError("Expected reviewed main-only deployments")
if bucket not in [b["Name"] for page in s3.get_paginator("list_buckets").paginate() for b in page["Buckets"]]:
    s3.create_bucket(Bucket=bucket)
target = dict(Bucket=bucket, ExpectedBucketOwner=account)
s3.put_public_access_block(**target, PublicAccessBlockConfiguration={
    "BlockPublicAcls": True, "IgnorePublicAcls": True, "BlockPublicPolicy": True, "RestrictPublicBuckets": True})
s3.put_bucket_versioning(**target, VersioningConfiguration={"Status": "Enabled"})
s3.put_bucket_encryption(**target, ServerSideEncryptionConfiguration={
    "Rules": [{"ApplyServerSideEncryptionByDefault": {"SSEAlgorithm": "AES256"}}]})
s3.put_bucket_policy(**target, Policy=tls)
print("State bucket ready")
if provider not in [p["Arn"] for p in iam.list_open_id_connect_providers()["OpenIDConnectProviderList"]]:
    iam.create_open_id_connect_provider(Url="https://" + host, ClientIDList=["sts.amazonaws.com"])
role = "AccountFactory"
try:
    current = iam.get_role(RoleName=role)["Role"]
    if current["AssumeRolePolicyDocument"] != json.loads(trust):
        raise RuntimeError("Unexpected existing role")
except iam.exceptions.NoSuchEntityException:
    iam.create_role(RoleName=role, AssumeRolePolicyDocument=trust)
iam.put_role_policy(RoleName=role, PolicyName="ProvisionAccounts", PolicyDocument=policy)
print("Role ready")
