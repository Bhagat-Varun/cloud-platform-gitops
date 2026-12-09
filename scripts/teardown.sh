#!/usr/bin/env bash
# Remove everything created by this project. Requires an explicit confirmation.
set -euo pipefail

if [ "${CONFIRM:-}" != "YES" ]; then
  echo "Refusing to tear down. Re-run with: CONFIRM=YES bash scripts/teardown.sh" >&2
  exit 1
fi

echo "==> Removing Argo CD Applications (drop finalizers first)"
for app in app-cloud-app platform-logging-promtail platform-logging-loki \
           platform-cert-manager-issuers platform-cert-manager \
           platform-ingress-nginx platform-sealed-secrets \
           platform-monitoring platform-root; do
  kubectl patch application "$app" -n argocd --type merge \
    -p '{"metadata":{"finalizers":[]}}' >/dev/null 2>&1 || true
  kubectl delete application "$app" -n argocd --ignore-not-found >/dev/null 2>&1 || true
done

echo "==> Removing local Helm releases"
helm uninstall cloud-app -n cloud-app >/dev/null 2>&1 || true

echo "==> Deleting kind cluster"
if kind get clusters 2>/dev/null | grep -qx cloud-platform; then
  kind delete cluster --name cloud-platform
fi

echo "==> Optional AWS teardown (only when DESTROY_AWS=YES)"
if [ "${DESTROY_AWS:-NO}" = "YES" ]; then
  terraform -chdir=terraform/aws-eks destroy -auto-approve -var-file=terraform.tfvars
  echo "WARNING: also delete the S3 bucket and DynamoDB table from the bootstrap stack."
fi

echo "Teardown complete."
