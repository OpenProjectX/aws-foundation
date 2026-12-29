"""Render Kubernetes JSON from public config only. Secret values stay on the node."""
import json
from pathlib import Path

resources = []


def add(kind, name, spec, group="v1"):
    obj = dict(kind=kind, apiVersion=group, metadata={"name": name, "namespace": "identity"})
    obj["spec"] = spec
    resources.append(obj)


def app(name, image, port, *, args=None, env=None, secret=None, storage=None, uid=None,
        sources=(), volumes=None, mounts=None, memory="512Mi"):
    label = {"app": name}
    pod = {"automountServiceAccountToken": False, "volumes": volumes or [],
           "securityContext": {"seccompProfile": {"type": "RuntimeDefault"}}}
    if uid:
        pod["securityContext"].update(runAsUser=uid, runAsNonRoot=True, fsGroup=uid)
    container = {"name": name, "image": image, "args": args or [],
                 "env": [{"name": k, "value": v} for k, v in (env or {}).items()],
                 "securityContext": {"allowPrivilegeEscalation": False, "capabilities": {"drop": ["ALL"]}},
                 "volumeMounts": mounts or [], "resources": {"requests": {"memory": memory, "cpu": "100m"}}}
    if secret:
        container["envFrom"] = [{"secretRef": {"name": secret}}]
    if storage:
        size, path = storage
        add("PersistentVolumeClaim", name, {"accessModes": ["ReadWriteOnce"], "storageClassName": "local-path",
                                           "resources": {"requests": {"storage": size}}})
        pod["volumes"].append({"name": "database", "persistentVolumeClaim": {"claimName": name}})
        container["volumeMounts"].append({"name": "database", "mountPath": path})
    if port:
        add("Service", name, {"selector": label, "ports": [{"port": port}]})
        container["readinessProbe"] = {"tcpSocket": {"port": port}, "periodSeconds": 5}
    if name == "keycloak":
        container["readinessProbe"] = {"httpGet": {"path": "/health/ready", "port": 9000}}
    pod["containers"] = [container]
    add("NetworkPolicy", name, {"podSelector": {"matchLabels": label}, "policyTypes": ["Ingress"],
        "ingress": [{"from": [{"podSelector": {"matchLabels": {"app": source}}}],
                     "ports": [{"protocol": "TCP", "port": port}]} for source in sources]}, "networking.k8s.io/v1")
    add("Deployment", name, {"replicas": 1, "strategy": {"type": "Recreate"},
        "selector": {"matchLabels": label}, "template": {"metadata": {"labels": label}, "spec": pod}}, "apps/v1")


resources.append({"kind": "ConfigMap", "apiVersion": "v1", "metadata": {"name": "realms", "namespace": "identity"},
                  "data": {p.name: p.read_text() for p in sorted(Path(__file__).parent.glob("*-realm.json"))}})
app("postgres", "postgres:17-alpine@sha256:84962f84a57fd2e6333de040999ad81cb6497e10bbf428579955fec06c5db325",
    5432, secret="postgres", sources=["keycloak"], storage=("15Gi", "/var/lib/postgresql/data"),
    env={"POSTGRES_DB": "keycloak", "POSTGRES_USER": "keycloak", "PGDATA": "/var/lib/postgresql/data/db"}, uid=70)
# Isolate ApacheDS until a TLS certificate and a read-only workforce bind are configured.
app("directory", "ghcr.io/openprojectx/directory-server/apacheds@sha256:876de6d5d1f419377cc4183f4b2643e22b4453cb23c44136966c16e196c3d01f",
    10389, storage=("4Gi", "/var/lib/apacheds"), uid=10001, memory="1Gi", env={"JAVA_OPTS": "-Xmx768m"})
app("keycloak", "quay.io/keycloak/keycloak:26.8.4@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165",
    8080, args=["start", "--import-realm"], sources=["tunnel"], secret="keycloak", uid=1000, memory="2Gi",
    env={"KC_HOSTNAME": "https://login.openprojectx.org", "KC_PROXY_HEADERS": "xforwarded",
         "KC_HTTP_ENABLED": "true", "KC_HEALTH_ENABLED": "true", "KC_DB": "postgres",
         "KC_DB_URL": "jdbc:postgresql://postgres:5432/keycloak", "KC_DB_USERNAME": "keycloak",
         "JAVA_OPTS_KC_HEAP": "-Xms512m -Xmx1536m"},
    volumes=[{"name": "realms", "configMap": {"name": "realms"}}],
    mounts=[{"name": "realms", "mountPath": "/opt/keycloak/data/import", "readOnly": True}])
app("tunnel", "cloudflare/cloudflared@sha256:dc11db6ef602e6817b15649c3273ed7f468119fbe90d2879bcac2d2b5b52cf8a",
    None, args=["tunnel", "--no-autoupdate", "run"], secret="tunnel", uid=65532, memory="128Mi")
print(json.dumps({"apiVersion": "v1", "kind": "List", "items": resources}))
