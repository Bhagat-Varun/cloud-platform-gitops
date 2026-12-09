# Architecture — how to draw it in draw.io

Everything below is also available as a Mermaid diagram that renders directly on GitHub. Use the draw.io instructions when you want a polished PNG for the README; use Mermaid for the repository itself.

## draw.io step-by-step (exact boxes, arrows, colours and layout)

Canvas: **1600 x 900**, grid on, rounded rectangles, 2px strokes, font 14px.

| # | Box label | x | y | w | h | Fill | Stroke | Text colour |
|---|---|---:|---:|---:|---:|---|---|---|
| 1 | Developer / Browser | 40 | 360 | 180 | 110 | `#1E293B` | `#38BDF8` | `#E2E8F0` |
| 2 | DNS `app.localtest.me` → 127.0.0.1 | 270 | 360 | 220 | 110 | `#1E293B` | `#38BDF8` | `#E2E8F0` |
| 3 | ingress-nginx (TLS terminate) | 540 | 360 | 230 | 110 | `#0F3D5C` | `#22D3EE` | `#ECFEFF` |
| 4 | Service `cloud-app:8000` | 820 | 360 | 210 | 110 | `#0F3D5C` | `#22D3EE` | `#ECFEFF` |
| 5 | Pod `cloud-app` (FastAPI) | 1080 | 300 | 240 | 120 | `#3B1D63` | `#A78BFA` | `#F5F3FF` |
| 6 | Pod `cloud-app-redis` | 1080 | 520 | 240 | 120 | `#3B1D63` | `#A78BFA` | `#F5F3FF` |
| 7 | SealedSecret controller | 1080 | 690 | 240 | 100 | `#4C1D24` | `#FB7185` | `#FFF1F2` |
| 8 | GitHub repo (GitOps source of truth) | 40 | 90 | 260 | 120 | `#14532D` | `#34D399` | `#ECFDF5` |
| 9 | GitHub Actions CI | 350 | 90 | 240 | 120 | `#14532D` | `#34D399` | `#ECFDF5` |
| 10 | Docker Hub `varungucpc007/cloud-app` | 640 | 90 | 280 | 120 | `#14532D` | `#34D399` | `#ECFDF5` |
| 11 | Argo CD (app-of-apps) | 970 | 90 | 260 | 120 | `#14532D` | `#34D399` | `#ECFDF5` |
| 12 | Prometheus + Grafana (monitoring ns) | 540 | 700 | 250 | 110 | `#312E81` | `#818CF8` | `#EEF2FF` |
| 13 | Loki + Promtail (logging ns) | 820 | 700 | 230 | 110 | `#312E81` | `#818CF8` | `#EEF2FF` |

### Arrows (all solid, 2px, labelled, arrowhead at target)

1. 1 → 2: "GET https://" (colour `#38BDF8`)
2. 2 → 3: "resolve to localhost:80" (`#38BDF8`)
3. 3 → 4: "TLS terminated, plain HTTP" (`#22D3EE`)
4. 4 → 5: "ClusterIP :8000" (`#22D3EE`)
5. 5 → 6: "INCR hits / GET" (`#A78BFA`)
6. 8 → 9: "git push / PR" (`#34D399`)
7. 9 → 10: "build, scan, push SHA tag" (`#34D399`)
8. 9 → 8: "commit new image.tag" (`#FBBF24`, dashed)
9. 8 → 11: "Argo watches main" (`#34D399`)
10. 11 → 10: "pull pinned SHA" (`#34D399`)
11. 11 → 5: "sync + selfHeal" (`#34D399`)
12. 11 → 7: "sync SealedSecret" (`#FB7185`)
13. 7 → 6: "decrypt → Secret" (`#FB7185`)
14. 5 → 12: "/metrics scrape" (`#818CF8`)
15. 5 → 13: "JSON logs" (`#818CF8`)
16. 12 → 1: "RED dashboard" (`#818CF8`, dashed)

### Layout rule

Top row = GitOps control plane (boxes 8–11, left to right). Middle row = runtime request path (boxes 1–6, left to right). Bottom row = security and observability (boxes 7, 12, 13). Add a light background `#0B1120` and a title text "cloud-platform-gitops — GitOps delivery + runtime request flow".

## Mermaid version (renders on GitHub)

```mermaid
flowchart LR
  subgraph GITOPS["GitOps control plane"]
    G["GitHub repo<br/>cloud-platform-gitops"] -->|git push / PR| CI["GitHub Actions<br/>ruff → pytest → build → Trivy"]
    CI -->|SHA + latest| DH["Docker Hub<br/>varungucpc007/cloud-app"]
    CI -.->|commit image.tag| G
    G -->|watches main| AC["Argo CD<br/>app-of-apps"]
    DH -->|pull pinned SHA| AC
  end

  subgraph RUNTIME["Runtime request path"]
    U["Browser"] -->|GET https://| DNS["DNS<br/>app.localtest.me"]
    DNS -->|127.0.0.1:80| ING["ingress-nginx<br/>TLS terminate"]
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

## Full request flow (narration for the demo)

**User → data:** the user types `https://app.localtest.me/`. `localtest.me` resolves to `127.0.0.1` by DNS wildcard, so no hosts-file edit is needed. The request hits host port 80/443 mapped into the `ingress-ready` kind worker, where `ingress-nginx` terminates TLS using a cert-manager-issued secret `cloud-app-tls`, forwards plain HTTP to `Service/cloud-app:8000`, which selects the FastAPI pods. `GET /` returns the dashboard HTML; the browser then polls `/api/info` every 2 seconds; `GET /api/hits` performs `INCR hits` against `cloud-app-redis:6379` using the password from the decrypted Secret. Prometheus scrapes `/metrics` through the `ServiceMonitor`, Promtail tails the JSON logs into Loki.

**Git → cluster:** a push to `main` triggers GitHub Actions: ruff → pytest+coverage → buildx build with GHA layer cache → Trivy fail on HIGH/CRITICAL and SARIF upload → push `:<full SHA>`, `:<12-char SHA>` and `:latest` to Docker Hub → a commit rewriting `charts/cloud-app/values.yaml` with `[skip ci]`. Argo CD's `platform-root` Application sees the commit, refreshes the child `app-cloud-app`, renders the Helm chart with the new SHA, and performs a server-side apply with `prune` and `selfHeal`. The Deployment rolls because the pod template changed.
