#!/usr/bin/env bash
# Install Argo CD and create the app-of-apps root. [LOCAL-FREE]
set -euo pipefail

ARGO_VERSION="v3.6.4"
REPO_RAW="https://raw.githubusercontent.com/argoproj/argo-cd/${ARGO_VERSION}/manifests/install.yaml"

echo "==> Installing Argo CD ${ARGO_VERSION}"
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd --server-side --force-conflicts -f "$REPO_RAW"

echo "==> Waiting for Argo CD"
kubectl -n argocd rollout status deploy/argocd-server --timeout=300s
kubectl -n argocd rollout status deploy/argocd-application-controller --timeout=300s
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=300s

echo "==> Creating AppProject and root Application"
kubectl apply -f argocd/projects/platform-project.yaml
kubectl apply -f argocd/apps/root-app.yaml

echo "==> Initial admin password"
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d && echo

echo "==> UI: start this in another terminal:"
echo "    kubectl -n argocd port-forward svc/argocd-server 8080:443"
echo "    open https://localhost:8080  (user: admin)"
