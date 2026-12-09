#!/usr/bin/env bash
# Generate enough load to push the CPU-based HPA past 70%. [LOCAL-FREE]
set -euo pipefail

URL="${1:-https://app.localtest.me/api/hits}"
DURATION="${DURATION:-60}"
PARALLEL="${PARALLEL:-40}"

echo "Hammering $URL for ${DURATION}s with ${PARALLEL} parallel workers..."
end=$((SECONDS + DURATION))
while [ "$SECONDS" -lt "$end" ]; do
  seq 1 "$PARALLEL" | xargs -P "$PARALLEL" -I{} curl -ks -o /dev/null "$URL" || true
done

echo "HPA status:"
kubectl get hpa -n cloud-app
echo "Pod status:"
kubectl get pods -n cloud-app -o wide
