#!/usr/bin/env bash
# A repeatable 3-minute walkthrough. Prints each command before running it. [LOCAL-FREE]
set -euo pipefail

step() {
  echo
  echo "============================================================"
  echo "$1"
  echo "============================================================"
  echo "\$ $2"
  eval "$2"
  sleep 2
}

step "1. Local app + Redis" "curl -fsS http://localhost:8000/api/info"
step "2. Live dashboard" "curl -fsS -o /dev/null -w '%{http_code}\n' http://localhost:8000/"
step "3. Prometheus metrics" "curl -fsS http://localhost:8000/metrics | grep http_requests_total | head -5"
step "4. Helm rendered manifests" "helm template cloud-app charts/cloud-app --namespace cloud-app | grep '^kind:' | sort | uniq -c"
step "5. Argo CD applications" "kubectl get applications -n argocd"
step "6. GitOps tag pinned in the chart" "grep -n 'tag:' charts/cloud-app/values.yaml"
step "7. HPA" "kubectl get hpa -n cloud-app"
step "8. Sealed secret -> plain Secret" "kubectl get secret cloud-app-redis -n cloud-app"
step "9. Grafana dashboard ConfigMap" "kubectl get configmap -n monitoring -l grafana_dashboard=1"
step "10. TLS certificate" "kubectl get certificate -n cloud-app"
echo
echo "Demo complete. Capture docs/screenshots/02-app-dashboard.png and 05-argocd-synced.png."
