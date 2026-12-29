"""Send public deployment manifests to one verified SSM node, never secret values."""
import base64
import gzip
import json
import os
from pathlib import Path
import subprocess
import sys
import time

import boto3

node = sys.argv[1]
session = boto3.Session(region_name=os.environ["TF_VAR_region"])
account = session.client("sts").get_caller_identity()["Account"]
if account != os.environ["TF_VAR_infrastructure_account"] or account == os.environ["TF_VAR_management_account"]:
    raise RuntimeError("Unexpected workload account")
ec2 = session.client("ec2")
instance = ec2.describe_instances(InstanceIds=[node])["Reservations"][0]["Instances"][0]
tags = {x["Key"]: x["Value"] for x in instance["Tags"]}
if (tags.get("Name") != "identity-pilot" or instance["Architecture"] != "x86_64"
        or instance.get("InstanceLifecycle", "on-demand") != "on-demand"):
    raise RuntimeError("Unexpected deployment target")
ssm = session.client("ssm")
for _ in range(90):
    if any(i["PingStatus"] == "Online" for i in ssm.describe_instance_information(
            Filters=[{"Key": "InstanceIds", "Values": [node]}])["InstanceInformationList"]):
        break
    time.sleep(10)
else:
    raise TimeoutError("Node did not register")
directory = Path(__file__).parent / "identity"
files = {f: (directory / f).read_bytes() for f in ["install.sh", "secure-directory.sh"]}
files["resources.json"] = subprocess.check_output([sys.executable, directory / "render.py"])
commands = ["set -eu", "cloud-init status --wait >/dev/null", "work=$(mktemp -d)",
            "trap 'rm -r -- \"$work\"' EXIT", 'cd "$work"']
for name, content in files.items():
    payload = base64.b64encode(gzip.compress(content)).decode()
    commands.append(f"echo {payload} | base64 -d | gzip -d > {name}")
commands.append("bash install.sh")
cmd = ssm.send_command(DocumentName="AWS-RunShellScript", InstanceIds=[node],
                       Parameters={"commands": commands, "executionTimeout": ["2400"]})
for _ in range(260):
    time.sleep(10)
    try:
        status = ssm.get_command_invocation(CommandId=cmd["Command"]["CommandId"], InstanceId=node)["Status"]
    except ssm.exceptions.InvocationDoesNotExist:
        continue
    if status == "Success":
        print("Identity installation completed")
        break
    if status not in ("Pending", "InProgress", "Delayed"):
        raise RuntimeError("Inspect the private SSM command history")
else:
    raise TimeoutError("SSM deployment timed out")
