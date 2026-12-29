#!/bin/bash
# Called only through a local port forward before enabling directory clients.
set -euo pipefail
umask 077
uri="ldap://127.0.0.1:${1:?local port}"
admin='uid=admin,ou=system'
secret=${LDAP_PASSWORD_FILE:?password file}
[[ $(cat "$secret") =~ ^[a-f0-9]{64}$ ]]
bind() {
  ldapsearch -LLL -x -H "$uri" -D "$admin" -y "$1" -s base -b "$admin" dn >/dev/null 2>&1
}
if ! bind "$secret"; then
  first=$(mktemp)
  trap 'rm -- "$first"' EXIT
  printf %s secret >"$first"
  bind "$first" || exit 1
  ldapmodify -x -H "$uri" -D "$admin" -y "$first" <<LDIF
dn: uid=admin,ou=system
changetype: modify
replace: userPassword
userPassword: $(cat "$secret")
LDIF
  if bind "$first"; then exit 1; fi
fi
bind "$secret"
