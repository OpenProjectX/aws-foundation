"""Build a disabled workforce-only Keycloak client from AWS service provider metadata."""
import json
from pathlib import Path
import sys
from urllib.parse import urlsplit
import xml.etree.ElementTree as ET


def build(raw):
    if len(raw) > 512000 or b"<!" in raw:
        raise ValueError("Expected a plain AWS service provider metadata document")
    root = ET.fromstring(raw.decode("utf-8"))
    md = "{urn:oasis:names:tc:SAML:2.0:metadata}"
    if root.tag != md + "EntityDescriptor":
        raise ValueError("Expected a single EntityDescriptor")
    entity = root.attrib["entityID"]
    acs = [node.attrib["Location"] for node in root.findall(f"{md}SPSSODescriptor/{md}AssertionConsumerService")
           if node.get("Binding") == "urn:oasis:names:tc:SAML:2.0:bindings:HTTP-POST"]
    if len(acs) != 1:
        raise ValueError("Expected one regional AWS POST endpoint. Review multi-region metadata separately.")
    for url in [entity, acs[0]]:
        parsed = urlsplit(url)
        if (parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.port
                or not parsed.hostname.endswith((".amazonaws.com", ".awsapps.com", ".signin.aws", ".signin.aws.amazon.com"))
                or "*" in url or parsed.fragment):
            raise ValueError("Unexpected endpoint. Compare with IAM Identity Center before import.")
    return {
        "clientId": entity, "name": "AWS IAM Identity Center", "protocol": "saml",
        "enabled": False, "fullScopeAllowed": False, "redirectUris": acs,
        "attributes": {
            "saml.assertion.consumer.url.post": acs[0], "saml.force.post.binding": "true",
            "saml_name_id_format": "email", "saml_force_name_id_format": "true",
            "saml.server.signature": "true", "saml.assertion.signature": "true",
            "saml.signature.algorithm": "RSA_SHA256", "saml.client.signature": "false"
        }
    }


if __name__ == "__main__":
    print(json.dumps(build(Path(sys.argv[1]).read_bytes()), indent=2))
