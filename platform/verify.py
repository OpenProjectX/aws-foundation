"""Offline invariants for the initial identity installation."""
from pathlib import Path
import json
import subprocess
import sys

root = Path(__file__).parent
objects = json.loads(subprocess.check_output([sys.executable, root / "identity/render.py"]))["items"]
resources = {(x["kind"], x["metadata"]["name"]): x for x in objects}
assert len(objects) == len(resources) == 14
assert all(x["metadata"]["namespace"] == "identity" for x in objects)
realms = resources["ConfigMap", "realms"]["data"]
community = json.loads(realms["community-realm.json"])
staff = json.loads(realms["workforce-realm.json"])
assert community["registrationAllowed"] and community["verifyEmail"]
assert not staff["registrationAllowed"] and not staff["resetPasswordAllowed"]
assert not community.get("clients") and not community.get("components")
assert not resources["NetworkPolicy", "directory"]["spec"]["ingress"]
for (kind, name), obj in resources.items():
    if kind == "Deployment":
        pod = obj["spec"]["template"]["spec"]
        assert not pod["automountServiceAccountToken"]
        assert all("@sha256:" in c["image"] for c in pod["containers"])
        assert ("NetworkPolicy", name) in resources
    if kind == "Service":
        assert obj["spec"].get("type", "ClusterIP") == "ClusterIP"
print("Realm isolation, private services and image pins verified")

from workforce import build

sample = b'''<EntityDescriptor xmlns="urn:oasis:names:tc:SAML:2.0:metadata" entityID="https://test.awsapps.com/start">
<SPSSODescriptor><AssertionConsumerService Binding="urn:oasis:names:tc:SAML:2.0:bindings:HTTP-POST"
Location="https://example.signin.aws.amazon.com/platform/saml/acs/test"/></SPSSODescriptor></EntityDescriptor>'''
client = build(sample)
assert client["enabled"] is False and client["attributes"]["saml_name_id_format"] == "email"
try:
    build(sample.replace(b"example.signin.aws.amazon.com", b"example.invalid"))
except ValueError:
    pass
else:
    raise AssertionError("Unexpected ACS accepted")
