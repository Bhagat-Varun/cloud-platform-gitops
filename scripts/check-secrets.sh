#!/usr/bin/env bash
# Fails if a plaintext Kubernetes Secret or credential is being committed.
# SealedSecret resources are allowed because they contain ciphertext only.
set -euo pipefail

PATTERN="(kind:[[:space:]]*Secret([[:space:]]|\$)|(password|passwd|api[_-]?key|secret[_-]?key|access[_-]?token)[[:space:]]*:[[:space:]]*['\"]?[A-Za-z0-9+/=_-]{8,})"

files="$(git diff --cached --name-only --diff-filter=ACM 2>/dev/null || true)"
if [ -z "$files" ]; then
  files="$(git ls-files '*.yaml' '*.yml' '*.tf' '*.env' '*.sh' '*.json' 2>/dev/null || true)"
fi

failed=0
for file in $files; do
  [ -f "$file" ] || continue
  case "$file" in
    sealedsecret-*.yaml|*.example|.github/workflows/ci.yml) continue ;;
  esac
  if git check-ignore -q "$file" 2>/dev/null; then
    continue
  fi
  if grep -nEi "$PATTERN" "$file" >/dev/null 2>&1; then
    echo "ERROR: possible plaintext secret in $file" >&2
    grep -nEi "$PATTERN" "$file" >&2 || true
    failed=1
  fi
done

if [ "$failed" -ne 0 ]; then
  echo "Commit blocked. Use kubeseal and commit only SealedSecret resources." >&2
  exit 1
fi

echo "Secret check passed."
exit 0
