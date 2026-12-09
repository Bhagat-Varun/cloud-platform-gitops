# 3-minute demo script (record this)

Keep this file open on a second monitor. Total runtime: about 180 seconds. Record at 1080p, dark theme, 120% browser zoom.

## 00:00–00:20 — Hook: the live dashboard

1. Browser: `https://app.localtest.me/` — accept the self-signed certificate warning.
2. Say: *"This is a FastAPI backend plus Redis, running on a local kind cluster, deployed by Argo CD from a Git commit. The padlock is a cert-manager self-signed issuer because we are on $0 budget."*
3. Click **Increment hit counter** twice. Point at pod name, Git SHA, Redis green dot, uptime, RPS and the sparkline.

## 00:20–00:45 — Source of truth

4. Terminal: `grep -n 'tag:' charts/cloud-app/values.yaml`
5. GitHub tab: show the `chore(gitops): pin image to <sha> [skip ci]` commit made by the workflow.
6. Say: *"CI does not deploy. It writes the SHA into Git. Argo CD reads Git. That is the GitOps loop."*

## 00:45–01:15 — CI gates

7. GitHub Actions tab: show one successful run with jobs `1/6 lint` … `6/6 update Helm tag`.
8. Open the Security tab → Code scanning → Trivy SARIF entry.
9. Say: *"Trivy blocks HIGH and CRITICAL before anything is pushed. SARIF goes to the Security tab."*

## 01:15–01:45 — Argo CD selfHeal

10. `kubectl -n cloud-app scale deployment/cloud-app --replicas=0`
11. Argo CD UI: show the app briefly `OutOfSync`, then `Synced` as selfHeal restores 2 replicas.
12. `kubectl -n cloud-app get pods`
13. Say: *"I changed live state with kubectl. The controller diffed desired vs live and reverted it within about three minutes."*

## 01:45–02:15 — Secrets + HPA

14. `kubectl -n cloud-app get secret cloud-app-redis` — say: *"Plaintext only in memory; Git holds ciphertext from kubeseal."*
15. `bash scripts/load-test.sh` (run 30–45s) in one terminal; `kubectl get hpa -n cloud-app -w` in another.
16. Show replicas climbing: `kubectl get pods -n cloud-app | wc -l`.

## 02:15–02:45 — Observability

17. Grafana: `https://app.localtest.me` → port-forward `make grafana-ui` → `localhost:3000`, open **cloud-app - RED metrics**. Point at request rate, 5xx %, p50/p95/p99.
18. Explore → Loki → LogQL: `{app="cloud-app"} | json | level="error"` — say: *"Structured JSON logs, same labels as the metrics."*

## 02:45–03:00 — Close

19. `kubectl get applications -n argocd`
20. Say: *"One root Application manages six child Applications. Everything is reproducible with `make kind-create` then `make argocd-install`. The full commands and screenshots are in the README."*

## Capture list

| Filename | Moment |
|---|---|
| `docs/screenshots/02-app-dashboard.png` | step 3 |
| `docs/screenshots/03-metrics.png` | step 18 Grafana |
| `docs/screenshots/05-argocd-synced.png` | step 10 before drift |
| `docs/screenshots/06-selfheal.png` | step 12 after revert |
| `docs/screenshots/10-hpa-load.png` | step 16 |
