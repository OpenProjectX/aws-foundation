#!/bin/bash
set -euo pipefail
test "$(uname -m)" = x86_64
systemctl enable --now amazon-ssm-agent
install -d -m 700 /etc/rancher/k3s
cat > /etc/rancher/k3s/config.yaml <<'YAML'
secrets-encryption: true
disable:
  - traefik
  - servicelb
write-kubeconfig-mode: "0600"
YAML
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
cd "$work"
fetch() {
  curl --proto '=https' --proto-redir '=https' -fsSL --retry 4 "$1" -o "$2"
  echo "$3  $2" | sha256sum -c -
}
fetch https://github.com/k3s-io/k3s/releases/download/v1.37.4%2Bk3s1/k3s k3s ad6b0a993104a25431e33689048daa021c446e0dbe084da22ab3efe4cea65107
fetch https://get.helm.sh/helm-v4.3.3-linux-amd64.tar.gz helm.tgz 6cdf79e68da335e67f615c89c9ff090ff4733dbfef5ee8fd5f93ffbdd7460656
fetch https://releases.rancher.com/server-charts/stable/rancher-2.16.0.tgz rancher.tgz d4d2f0cb4e6bdf1a797dfa416a375830594fa31eea04283a764a9a9ce3c849b7
tar xzf helm.tgz linux-amd64/helm
install -m 755 linux-amd64/helm k3s /usr/local/bin/
ln -sf /usr/local/bin/k3s /usr/local/bin/kubectl
cat >/etc/systemd/system/k3s.service <<'UNIT'
[Unit]
After=network-online.target
Wants=network-online.target
[Service]
Type=notify
Delegate=yes
KillMode=process
Restart=always
RestartSec=5
LimitNOFILE=1048576
TasksMax=infinity
ExecStartPre=-/sbin/modprobe br_netfilter
ExecStartPre=-/sbin/modprobe overlay
ExecStart=/usr/local/bin/k3s server
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now k3s
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
kubectl wait --for=condition=Ready nodes --all --timeout=300s
helm upgrade --install rancher ./rancher.tgz -n cattle-system --create-namespace \
  --set hostname=rancher-aws.openprojectx.org --set replicas=1 --set ingress.enabled=false \
  --set tls=external --set auditLog.level=1 --wait --timeout 15m
