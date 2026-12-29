#!/bin/bash
# Invoked by SSM as root. Only non-secret payloads travel through Run Command.
set -euo pipefail
umask 077
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
export PATH=/usr/local/bin:$PATH
dnf -q install -y openldap-clients jq
kubectl -n cattle-system rollout status deploy/rancher --timeout=900s
kubectl create namespace identity --dry-run=client -o yaml | kubectl apply -f -
k() { kubectl -n identity "$@"; }
safe=$(mktemp -d /run/identity.XXXXXXXX)
trap 'if [[ -n ${pf:-} ]]; then kill "$pf" || true; fi; rm -r -- "$safe"' EXIT
get() {
  aws ssm get-parameter --name "/identity/$1" --with-decryption --query Parameter.Value --output text |
    python3 -c 'import sys; value=sys.stdin.read().rstrip("\n"); assert value and value!="None" and "\n" not in value; sys.stdout.write(value)' >"$safe/$2"
}
create() {
  local name=$1
  shift
  k create secret generic "$name" "$@" --dry-run=client -o json | k apply --server-side -f -
}
for field in SMTP_HOST SMTP_USER SMTP_PASSWORD SMTP_FROM; do get "$field" "$field"; done
get TUNNEL_TOKEN TUNNEL_TOKEN
# Generated values are stable across reruns and must be backed up with cluster data.
for field in postgres directory bootstrap; do
  if [[ -z $(k get secret "seed-$field" --ignore-not-found -o name) ]]; then
    openssl rand -hex 32 | tr -d '\n' >"$safe/$field"
    k create secret generic "seed-$field" --from-file="value=$safe/$field"
  fi
  k get secret "seed-$field" -o jsonpath='{.data.value}' | base64 -d >"$safe/$field"
  test "$(wc -c <"$safe/$field")" = 64
done
create postgres --from-file="POSTGRES_PASSWORD=$safe/postgres"
create keycloak --from-file="KC_DB_PASSWORD=$safe/postgres" --from-literal=KC_BOOTSTRAP_ADMIN_USERNAME=bootstrap \
  --from-file="KC_BOOTSTRAP_ADMIN_PASSWORD=$safe/bootstrap" --from-file="$safe/SMTP_HOST" \
  --from-file="$safe/SMTP_USER" --from-file="$safe/SMTP_PASSWORD" --from-file="$safe/SMTP_FROM"
create tunnel --from-file="$safe/TUNNEL_TOKEN"
jq '.items |= map(select(.kind != "Deployment" or .metadata.name != "tunnel"))' resources.json | k apply -f -
k rollout status deploy/directory --timeout=300s
k port-forward deploy/directory 13890:10389 --address 127.0.0.1 >"$safe/forward" 2>&1 &
pf=$!
for attempt in {1..30}; do
  kill -0 "$pf"
  if grep -q 'Forwarding from' "$safe/forward"; then break; fi
  sleep 1
done
grep -q 'Forwarding from' "$safe/forward"
LDAP_PASSWORD_FILE="$safe/directory" bash secure-directory.sh 13890
k rollout status deploy/postgres --timeout=300s
k rollout status deploy/keycloak --timeout=600s
jq '.items |= map(select(.kind == "Deployment" and .metadata.name == "tunnel"))' resources.json | k apply -f -
k rollout status deploy/tunnel --timeout=300s
