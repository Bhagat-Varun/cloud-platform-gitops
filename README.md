# cloud-platform-gitops

[![CI](https://github.com/Bhagat-Varun/cloud-platform-gitops/actions/workflows/ci.yml/badge.svg)](https://github.com/Bhagat-Varun/cloud-platform-gitops/actions/workflows/ci.yml)
[![Trivy](https://img.shields.io/badge/Trivy-HIGH%2FCRITICAL%20blocked-red?logo=aquasecurity)](https://github.com/Bhagat-Varun/cloud-platform-gitops/security/code-scanning)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Terraform](https://img.shields.io/badge/Terraform-1.17.3-844FBA?logo=terraform)](terraform/)
[![Kubernetes](https://img.shields.io/badge/Kubernetes-v1.37.3-326CE5?logo=kubernetes)](charts/)
[![Argo CD](https://img.shields.io/badge/Argo%20CD-v3.6.4-EF7B4F?logo=argocd)](argocd/)
[![GitHub Pages](https://img.shields.io/badge/site-live-brightgreen)](https://Bhagat-Varun.github.io/cloud-platform-gitops/)

**A complete, production-style DevOps platform that runs locally on kind for $0.** FastAPI + Redis, a six-gate CI pipeline with Trivy, a real GitOps loop through Argo CD, Sealed Secrets, cert-manager TLS, Prometheus/Grafana RED dashboards, Loki logs and Terraform for both kind and optional EKS.

**Live project page:** https://Bhagat-Varun.github.io/cloud-platform-gitops/

> **Local build only by default.** Images are built and loaded into kind with `make docker-build` / `make kind-load`. Publishing to Docker Hub is optional and only runs in CI when `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN` repository secrets are set.

---

## Table of contents

- [Why this project](#why-this-project)
- [Architecture](#architecture)
- [Request flows](#request-flows)
- [Tools and pinned versions](#tools-and-pinned-versions)
- [Quick start (3 commands)](#quick-start-3-commands)
- [What each step built](#what-each-step-built)
- [Cost](#cost)
- [Screenshots](#screenshots)
- [Troubleshooting](#troubleshooting)
- [Resume and interview kit](#resume-and-interview-kit)
- [Teardown](#teardown)

---

## Why this project

Most portfolios show YAML snippets. This one shows a **closed loop**: CI never deploys — it commits an immutable image SHA into a Helm values file, and Argo CD applies it. Everything is pinned, reproducible, labelled by cost, and runs on a laptop. The EKS code is real and valid but strictly optional.

## Architecture

Full draw.io instructions (box coordinates, colours, arrows and layout) are in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md). The Mermaid version below renders on GitHub:

```mermaid
flowchart LR
  subgraph GITOPS["GitOps control plane"]
    G["GitHub repo<br/>cloud-platform-gitops"] -->|git push / PR| CI["GitHub Actions<br/>ruff → pytest → buildx → Trivy"]
    CI -->|SHA + latest| DH["Docker Hub<br/>varungucpc007/cloud-app"]
    CI -.->|commit image.tag| G
    G -->|watches main| AC["Argo CD<br/>app-of-apps"]
    DH -->|pull pinned SHA| AC
  end
  subgraph RUNTIME["Runtime request path"]
    U["Browser"] -->|GET https://| DNS["DNS<br/>app.localtest.me → 127.0.0.1"]
    DNS -->|host port 80/443| ING["ingress-nginx<br/>TLS termination"]
    ING -->|ClusterIP :8000| SVC["Service cloud-app"]
    SVC --> POD["Pod cloud-app<br/>FastAPI"]
    POD -->|INCR hits| REDIS["Pod cloud-app-redis"]
  end
  subgraph PLATFORM["Security + observability"]
    SS["Sealed Secrets controller"] -->|decrypt| REDIS
    AC -->|sync + selfHeal| POD
    AC -->|sync SealedSecret| SS
    POD -->|/metrics| PROM["Prometheus + Grafana"]
    POD -->|JSON logs| LOKI["Loki + Promtail"]
  end
  classDef git fill:#14532D,stroke:#34D399,color:#ECFDF5;
  classDef run fill:#0F3D5C,stroke:#22D3EE,color:#ECFEFF;
  classDef plat fill:#312E81,stroke:#818CF8,color:#EEF2FF;
  class G,CI,DH,AC git;
  class U,DNS,ING,SVC,POD,REDIS run;
  class SS,PROM,LOKI plat;
```

### Request flow: user → data

1. Browser resolves `https://app.localtest.me/` — the `localtest.me` wildcard DNS points to `127.0.0.1`, so no hosts-file edit is needed.
2. Host ports 80/443 are mapped by kind into the single worker labelled `ingress-ready=true`.
3. `ingress-nginx` (DaemonSet, `hostNetwork: true`) terminates TLS with the cert-manager-issued `cloud-app-tls` secret.
4. Traffic goes to `Service/cloud-app:8000` → a FastAPI pod. `GET /` serves the dashboard.
5. The dashboard polls `/api/info` every 2s; the hit button calls `/api/hits`, which does `INCR hits` against `cloud-app-redis:6379` using the password from the decrypted Secret.
6. Prometheus scrapes `/metrics` via `ServiceMonitor`; Promtail ships JSON logs to Loki.

### Request flow: git push → cluster

1. Push to `main` → GitHub Actions: ruff → pytest+coverage → buildx (GHA cache) → Trivy (fail HIGH/CRITICAL, SARIF to Security tab).
2. Image is pushed as `:<full SHA>`, `:<12-char SHA>` and `:latest`.
3. The final job `sed`-replaces `image.tag` in `charts/cloud-app/values.yaml` and commits with `[skip ci]`.
4. Argo CD's `platform-root` watches the repo, refreshes child `app-cloud-app`, renders the chart and server-side applies. With `prune` and `selfHeal`, live drift is reverted automatically.

## Request flow internals (interview-ready)

- **selfHeal:** the application controller compares Git-rendered `desired` manifests with live cluster objects every ~3 minutes. When a managed field differs and `selfHeal: true`, it re-applies the desired object. Ownership metadata prevents overwriting fields owned by other controllers.
- **prune:** resources carrying Argo's tracking annotation but absent from Git are deleted during sync.
- **HPA:** `autoscaling/v2` uses metrics-server CPU utilisation against a 70% target, bounded by 2–10 replicas, with a stabilization window.
- **Sealed Secrets:** kubeseal encrypts with the controller's public key; only the in-cluster private key decrypts, so Git holds ciphertext only.

## Tools and pinned versions

| Tool | Pinned version | Cost label | Purpose |
|---|---|---|---|
| Windows + WSL2 + Docker Desktop | 4.102.0 | [LOCAL-FREE] | Host runtime |
| Kubernetes / kubectl | v1.37.3 | [LOCAL-FREE] | Cluster API |
| kind | v0.33.0 | [LOCAL-FREE] | 1 control-plane + 2 workers |
| Helm | v4.3.3 | [LOCAL-FREE] | Chart rendering (Argo CD embeds its own) |
| Terraform | 1.17.3 | [LOCAL-FREE] / [AWS] | kind wrapper + EKS |
| Argo CD | v3.6.4 | [LOCAL-FREE] | GitOps controller |
| Sealed Secrets / kubeseal | v0.41.2 / chart 2.22.0 | [LOCAL-FREE] | Encrypted secrets |
| ingress-nginx | chart 4.15.1 | [LOCAL-FREE] | Ingress + TLS |
| cert-manager | v1.21.3 | [LOCAL-FREE] / [AWS] | TLS certificates |
| kube-prometheus-stack | chart 94.6.0 | [LOCAL-FREE] | Prometheus + Grafana |
| Loki / Promtail | charts 7.7.0 / 6.17.1 | [LOCAL-FREE] | Logs |
| FastAPI / Redis / prometheus-client | 0.166.0 / 8.2.0 / 0.26.0 | [LOCAL-FREE] | App dependencies |
| ruff / pytest | 0.17.6 / 9.2.0 | [LOCAL-FREE] | CI gates |

## Quick start (3 commands)

Prerequisites: WSL2 Ubuntu, Docker Desktop with WSL integration, `kubectl`, `kind`, `helm`, `terraform`, `kubeseal`, `argocd`, `gh`. Verify with `make prereq`.

```bash
git clone https://github.com/Bhagat-Varun/cloud-platform-gitops.git && cd cloud-platform-gitops
make kind-create
make argocd-install
```

Then:

```bash
make argocd-password      # initial admin password
make argocd-ui            # https://localhost:8080
```

Open https://app.localtest.me/ (accept the self-signed warning). To run just the app without Kubernetes: `make compose-up` → http://localhost:8000/.

## What each step built

| Step | Summary | Cost |
|---|---|---|
| 0 | Windows prerequisites, pinned versions, locked repo tree | [LOCAL-FREE] |
| 1 | FastAPI + Redis, 7 endpoints, RED metrics, 8 tests, non-root Dockerfile, compose | [LOCAL-FREE] |
| 2 | 6-job GitHub Actions pipeline with Trivy SARIF and GitOps tag commit | [LOCAL-FREE] |
| 3 | Terraform: kind (1+2, ports 80/443) and EKS (VPC, NAT, node group, remote state) | [LOCAL-FREE] + [AWS-COSTS-MONEY] |
| 4 | Helm chart: 12 templates, HPA, probes, NetworkPolicies, ServiceMonitor, PrometheusRule | [LOCAL-FREE] |
| 5 | Argo CD app-of-apps, `prune`, `selfHeal`, drift demo | [LOCAL-FREE] |
| 6 | Sealed Secrets, kubeseal workflow, key backup, pre-commit secret check | [LOCAL-FREE] |
| 7 | Prometheus + Grafana + Loki/Promtail via Argo CD, RED dashboard, alerts | [LOCAL-FREE] |
| 8 | ingress-nginx + cert-manager self-signed locally; ACME on EKS | [LOCAL-FREE] + [AWS-COSTS-MONEY] |
| 9 | README, draw.io + Mermaid architecture, tools table, screenshots, troubleshooting | [LOCAL-FREE] |
| 10 | Resume bullets, LinkedIn description, 60-second pitch, 10 interview Q&A | [LOCAL-FREE] |
| 11 | Live dashboard UI, GitHub Pages site, demo/teardown scripts | [LOCAL-FREE] |

## Cost

**[LOCAL-FREE] $0:** every command above runs on kind with Docker Desktop. No cloud account, no credit card.

**[AWS-COSTS-MONEY] optional EKS:** approximately **$0.34/hour (~$250/month)** for 2 × `m5.large` on-demand, the EKS control plane ($0.10/hr) and one NAT gateway; data transfer and the LoadBalancer are extra. Let's Encrypt certificates are free; the NLB/ALB is ~$0.02–0.03/hr.

Mandatory teardown for every AWS step:

```bash
# [AWS-COSTS-MONEY] ~$0.34/hour stopped after this command
make tf-destroy-aws
# or
terraform -chdir=terraform/aws-eks destroy -auto-approve -var-file=terraform/aws-eks/terraform.tfvars
```

Also delete the S3 state bucket and DynamoDB lock table created by `terraform/aws-eks/bootstrap`. Forgetting this is the most expensive mistake in the project.

## Screenshots

Screenshot files live in `docs/screenshots/`. Capture the exact screens described in each step's "SCREENSHOT TO TAKE" section and in [`docs/DEMO.md`](docs/DEMO.md).

| # | File | What must be visible |
|---|---|---|
| 00 | `docs/screenshots/00-prereq-versions.png` | All pinned tool versions |
| 01 | `docs/screenshots/01-docker-compose.png` | Both containers healthy, dashboard at :8000 |
| 02 | `docs/screenshots/02-app-dashboard.png` | Pod, SHA, version, green Redis, hits, RPS, sparkline |
| 03 | `docs/screenshots/03-metrics.png` | `http_requests_total` and histogram in `/metrics` |
| 04 | `docs/screenshots/04-helm-template.png` | `helm template` output with all kinds |
| 05 | `docs/screenshots/05-argocd-synced.png` | All Applications `Healthy` + `Synced` |
| 06 | `docs/screenshots/06-selfheal.png` | OutOfSync → Synced after drift |
| 07 | `docs/screenshots/07-sealed-secret.png` | SealedSecret → Secret → pod env |
| 08 | `docs/screenshots/08-grafana-red.png` | 4 RED panels with real data |
| 09 | `docs/screenshots/09-ingress-tls.png` | `kubectl get certificate` Ready=True |
| 10 | `docs/screenshots/10-hpa-load.png` | HPA replicas increasing under load |
| 11 | `docs/screenshots/11-github-pages.png` | Published GitHub Pages site |

Example placeholders (replace with captured PNGs):

![Live dashboard](docs/screenshots/02-app-dashboard.png)
![Argo CD synced](docs/screenshots/05-argocd-synced.png)
![Grafana RED dashboard](docs/screenshots/08-grafana-red.png)

A real public URL for the cluster app requires a cloud host and a real domain. For a $0 portfolio, embed a short demo GIF/MP4 in this README instead: record with OBS while following `docs/DEMO.md`, then add `![Demo](docs/screenshots/demo.gif)`.

## Troubleshooting

| Symptom | Cause | Exact fix |
|---|---|---|
| `Cannot connect to the Docker daemon` in WSL | WSL integration off | Docker Desktop → Settings → Resources → WSL Integration → Ubuntu-24.04 ON; `wsl --shutdown`, reopen |
| kind cluster hangs waiting for control plane | <6 GB WSL RAM or port 80/443 conflict | `.wslconfig` `memory=10GB`; `netstat -ano \| findstr ":80 "`; `kind delete cluster --name cloud-platform` |
| `/bin/bash^M: bad interpreter` | CRLF line endings | `git config --global core.autocrlf input`; `sed -i 's/\r$//' scripts/*.sh` |
| Argo app `OutOfSync` forever | Chart values commit not visible | `argocd app get app-cloud-app --refresh`; check `git log -1 charts/cloud-app/values.yaml` |
| Pods `ImagePullBackOff` | Wrong tag or Docker Hub rate limit | `grep 'tag:' charts/cloud-app/values.yaml`; `docker pull varungucpc007/cloud-app:<sha>` |
| `readyz` returns 503 | Redis password mismatch | `kubectl -n cloud-app get secret cloud-app-redis -o jsonpath='{.data.redis-password}' \| base64 -d` |
| Prometheus shows no `http_requests_total` | ServiceMonitor labels not selected | Check `release: kube-prometheus-stack` label and `serviceMonitorSelectorNilUsesHelmValues: false` |
| Grafana dashboard missing | ConfigMap lacks sidecar label | `make dashboards-apply`; `kubectl get cm -n monitoring -l grafana_dashboard=1` |
| Argo CD login password not found | Initial secret rotated | `make argocd-password` or reset via `argocd account update-password` |
| SealedSecret pod not starting | Example ciphertext bound to another cluster | Regenerate with `kubeseal` using this cluster's public key (`make sealed-seal`) |

## Resume and interview kit

See [`docs/RESUME.md`](docs/RESUME.md) for 5 quantified resume bullets, a LinkedIn project description, a 60-second interview pitch and 10 likely interview questions with short answers.

## Teardown

```bash
CONFIRM=YES make teardown            # removes Argo apps, Helm release and kind cluster
CONFIRM=YES DESTROY_AWS=YES bash scripts/teardown.sh   # also destroys EKS if provisioned
```

## License

MIT — see [LICENSE](LICENSE).
