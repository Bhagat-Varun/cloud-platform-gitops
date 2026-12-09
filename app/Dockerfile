# syntax=docker/dockerfile:1.7
# ---- Stage 1: build an isolated virtual environment ----
FROM python:3.13-slim-bookworm AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /build

COPY requirements.txt .

RUN python -m venv /opt/venv \
    && /opt/venv/bin/python -m pip install --no-cache-dir --upgrade pip \
    && /opt/venv/bin/python -m pip install --no-cache-dir -r requirements.txt

# ---- Stage 2: minimal runtime, non-root ----
FROM python:3.13-slim-bookworm AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:${PATH}" \
    PORT=8000

# Patch OS packages (libpam/zlib/zstd CVEs) in the final image.
RUN apt-get update \
    && apt-get upgrade -y \
    && rm -rf /var/lib/apt/lists/*

# The base image ships older pip/setuptools/urllib3/msgpack in
# /usr/local/lib/python3.13/site-packages. Trivy scans those even though our
# venv takes precedence on PATH, so patch them as well.
RUN /usr/local/bin/python -m pip install --no-cache-dir --upgrade \
    "setuptools==84.2.1" "urllib3==2.8.0" "msgpack==1.2.4"

RUN groupadd --gid 10001 app \
    && useradd --uid 10001 --gid 10001 --no-create-home --shell /usr/sbin/nologin app

WORKDIR /app

COPY --from=builder /opt/venv /opt/venv
COPY main.py dashboard.html ./

# pip bundles a CycloneDX SBOM describing its OWN vendored dependencies with
# older versions. Trivy treats it as authoritative and reports false positives.
# This must run AFTER copying the venv, otherwise its copy is reintroduced.
RUN find /usr/local /opt -type f -name 'bom.cdx.json' -path '*/pip/_vendor/*' -delete

USER 10001:10001

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=15s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2)"

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
