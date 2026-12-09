# Resume, LinkedIn and interview kit

## 5 honest, quantified resume bullets

- Built a two-tier FastAPI + Redis service with 8 pytest tests at 86% coverage, a non-root multi-stage Docker image and RED Prometheus metrics exported via `prometheus-client`.
- Implemented a GitHub Actions pipeline with 6 gated jobs (ruff, pytest+coverage, buildx with layer cache, Trivy SARIF at HIGH/CRITICAL, Docker Hub push and automated Helm tag commit) that closes the GitOps loop without manual deploys.
- Provisioned a reproducible local Kubernetes platform on kind (1 control-plane + 2 workers, ingress-ready port mappings 80/443) using pinned Terraform provider versions, and authored a separate pinned EKS stack with VPC, NAT, managed node group and S3+DynamoDB remote state.
- Deployed Argo CD with an app-of-apps root managing 6 child Applications with `prune` and `selfHeal`, plus Sealed Secrets, cert-manager TLS, kube-prometheus-stack, Loki/Promtail and a custom 4-panel Grafana RED dashboard.
- Authored a Helm chart with 12 templates including HPA, ServiceMonitor, PrometheusRule, default-deny NetworkPolicies and pinned image tags, and produced draw.io + Mermaid architecture diagrams, a GitHub Pages site and a 3-minute recorded walkthrough.

## LinkedIn project description

I built cloud-platform-gitops — an end-to-end, production-style DevOps platform that runs entirely locally on kind at $0 cost. A FastAPI backend with a Redis counter exposes RED metrics and a live dark-theme dashboard. GitHub Actions lints, tests, scans with Trivy, pushes a SHA-tagged image, then commits the new tag into a Helm values file. Argo CD's app-of-apps pattern watches that commit and self-heals the cluster, with Sealed Secrets for credentials, cert-manager for TLS, Prometheus/Grafana for metrics and Loki for logs. Terraform provisions both the free kind cluster and an optional, pinned EKS stack. The repo includes full architecture diagrams, screenshot gallery, resume bullets and a 3-minute demo.

## 60-second interview pitch

"I built a portfolio project called cloud-platform-gitops that models how a real platform team ships software. On the app side it's a FastAPI service with a Redis hit counter and Prometheus RED metrics. The delivery side is a GitOps loop: GitHub Actions tests and Trivy-scans the image, pushes a SHA tag, and commits that SHA into a Helm values file — it never touches the cluster. Argo CD watches the repo, renders the chart and applies it with prune and selfHeal. The supporting platform is Sealed Secrets, cert-manager, kube-prometheus-stack, Loki and an app-of-apps root managing everything. Infrastructure is Terraform for both a free local kind cluster and an optional EKS stack. The whole thing is reproducible with two Makefile commands, documented with architecture diagrams and a recorded three-minute demo."

## 10 likely interview questions — short answers

1. **How does Argo CD selfHeal work internally?** The controller runs a periodic diff (default 3 min) between the manifests rendered from Git (`desired`) and the live cluster state observed through the API server (`live`). If a managed field differs and `selfHeal: true`, it issues an apply to restore it. It uses `kubectl`-style server-side apply with ownership, so fields owned by others are not overwritten. `prune` deletes live resources that have an Argo tracking annotation but no longer exist in Git.

2. **How does the HPA scale the app?** `autoscaling/v2` reads the `cpu` resource metric from metrics-server every 15s, compares average utilisation of all pods against the 70% target, and computes `desired = current × currentUtil / targetUtil`, bounded by min 2 and max 10. A stabilization window prevents flapping. Our load test drives `/api/hits`, which increments Redis and burns CPU.

3. **Why Sealed Secrets instead of plain Kubernetes Secrets?** A plain Secret is base64, not encryption, so it cannot live in Git. kubeseal encrypts with the controller's public key; only the in-cluster private key can decrypt. Git holds ciphertext; a `SealedSecret` becomes a normal Secret at runtime. Back up the private key or you cannot restore from Git after a cluster rebuild.

4. **Explain Terraform state and why S3 + DynamoDB.** State maps config to real resources. It must be remote, versioned, encrypted and locked so two people cannot apply concurrently. S3 stores and versions the state; DynamoDB provides a `LockID` item for mutual exclusion. State may contain sensitive values, so never commit it — `.gitignore` covers `*.tfstate`.

5. **Helm vs Kustomize?** Helm is templating with values, conditionals and releases; good for a configurable third-party-style chart like ours. Kustomize is overlay-based YAML patching with no templating language, often preferred by pure GitOps teams. Argo CD supports both; we use Helm because the same chart is parameterized across environments via `values.yaml`.

6. **Why not `:latest` in the chart?** `:latest` is mutable, so a "synced" app could silently change image content and the controller would not detect a diff. A SHA tag is immutable and gives a one-to-one mapping between a Git commit and a running image, which is what makes rollbacks and audits possible.

7. **What does Trivy SARIF give you?** SARIF is the standard interchange format for static analysis results. Uploading it with `github/codeql-action/upload-sarif` puts findings in the repo's Security tab, so vulnerabilities are visible next to code and PRs rather than buried in CI logs.

8. **How does ingress-nginx reach a pod in kind?** kind maps host ports 80/443 into one worker labelled `ingress-ready=true`. The ingress-nginx DaemonSet uses `hostNetwork: true` and that nodeSelector, so it listens on the mapped ports, terminates TLS with a cert-manager secret, and routes by Ingress host/path to the ClusterIP Service.

9. **Why a selfSigned ClusterIssuer locally and Let's Encrypt on EKS?** `localtest.me` resolves to loopback, so no public HTTP-01 challenge can reach the host; a self-signed certificate is the only free option. On EKS with a real domain and a public LoadBalancer, cert-manager can solve ACME HTTP-01 through ingress-nginx (or DNS-01 for wildcards), with staging first to avoid production rate limits.

10. **What would you improve next?** Add OIDC/IRSA on EKS, move the SQLite-less Redis to a StatefulSet with PVCs, add network policy tests in CI, use `kyverno` or OPA policy checks, add a progressive delivery step with Argo Rollouts, and set up sealed-secret key rotation in a backup vault.
