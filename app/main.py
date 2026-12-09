from __future__ import annotations

import logging
import os
import time
from collections import deque
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from pathlib import Path

import redis.asyncio as redis
from fastapi import FastAPI, Request, Response
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest
from pythonjsonlogger.json import JsonFormatter

# ---- Pin build metadata into the running process ----
APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
GIT_SHA = os.getenv("GIT_SHA", "dev")
POD_NAME = os.getenv("POD_NAME", "local")
REDIS_URL = os.getenv("REDIS_URL", "redis://localhost:6379/0")
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO")
DASHBOARD_PATH = Path(__file__).with_name("dashboard.html")

START_TIME = time.time()
RECENT_REQUESTS: deque[float] = deque(maxlen=2000)
RECENT_LATENCIES: deque[float] = deque(maxlen=2000)

# ---- Prometheus instrumentation (RED metrics) ----
REQUESTS = Counter(
    "http_requests_total",
    "Total HTTP requests",
    ["method", "path", "status"],
)
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request duration in seconds",
    ["method", "path", "status"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0),
)

# ---- Structured logs for Loki ----
logger = logging.getLogger("cloud-app")
_handler = logging.StreamHandler()
_handler.setFormatter(JsonFormatter("%(asctime)s %(levelname)s %(name)s %(message)s"))
logger.handlers = [_handler]
logger.setLevel(LOG_LEVEL)
logger.propagate = False

redis_client: redis.Redis | None = None


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    """Connect to Redis at startup and close cleanly on shutdown."""
    global redis_client
    redis_client = redis.from_url(REDIS_URL, decode_responses=True)
    try:
        await redis_client.ping()
        logger.info("redis connected", extra={"url": REDIS_URL})
    except Exception as exc:  # noqa: BLE001 - startup must not fail if Redis is still booting
        logger.warning("redis unavailable at startup", extra={"error": str(exc)})
    try:
        yield
    finally:
        if redis_client is not None:
            await redis_client.aclose()


app = FastAPI(title="cloud-app", version=APP_VERSION, lifespan=lifespan)


@app.middleware("http")
async def observe(request: Request, call_next):  # type: ignore[no-untyped-def]
    """Add method/path/status labels to every request and record structured logs."""
    started = time.time()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        elapsed = time.time() - started
        route = request.scope.get("route")
        path = getattr(route, "path", request.url.path)
        REQUESTS.labels(request.method, path, str(status)).inc()
        LATENCY.labels(request.method, path, str(status)).observe(elapsed)
        RECENT_REQUESTS.append(started)
        RECENT_LATENCIES.append(elapsed)
        logger.info(
            "request completed",
            extra={
                "method": request.method,
                "path": path,
                "status": status,
                "duration_ms": round(elapsed * 1000, 2),
            },
        )


async def redis_is_up() -> bool:
    if redis_client is None:
        return False
    try:
        await redis_client.ping()
        return True
    except Exception:  # noqa: BLE001 - any Redis failure means "not ready"
        return False


def rolling_rps(window_seconds: int = 10) -> float:
    cutoff = time.time() - window_seconds
    while RECENT_REQUESTS and RECENT_REQUESTS[0] < cutoff:
        RECENT_REQUESTS.popleft()
    return round(len(RECENT_REQUESTS) / window_seconds, 2)


def rolling_latency_ms() -> float:
    if not RECENT_LATENCIES:
        return 0.0
    return round((sum(RECENT_LATENCIES) / len(RECENT_LATENCIES)) * 1000, 2)


@app.get("/", response_class=HTMLResponse)
async def index() -> Response:
    """Serve the self-contained live dashboard page."""
    if DASHBOARD_PATH.exists():
        return FileResponse(DASHBOARD_PATH, media_type="text/html")
    return HTMLResponse("<h1>cloud-app</h1><p>dashboard.html is missing</p>")


@app.get("/api/hits")
async def hits() -> dict[str, object]:
    """Increment and return the Redis-backed hit counter."""
    if redis_client is None:
        return {"hits": 0, "redis": "down"}
    value = await redis_client.incr("hits")
    return {"hits": value, "redis": "up"}


@app.get("/api/info")
async def info() -> dict[str, object]:
    """Return identity, Redis health and live performance numbers for the UI."""
    up = await redis_is_up()
    return {
        "pod": POD_NAME,
        "git_sha": GIT_SHA,
        "version": APP_VERSION,
        "redis": "up" if up else "down",
        "uptime_seconds": round(time.time() - START_TIME, 1),
        "requests_per_second": rolling_rps(),
        "latency_ms": rolling_latency_ms(),
        "deployed_by": "Argo CD",
    }


@app.get("/healthz")
async def healthz() -> dict[str, str]:
    """Liveness probe: process is alive, independent of Redis."""
    return {"status": "ok", "pod": POD_NAME}


@app.get("/readyz")
async def readyz() -> JSONResponse:
    """Readiness probe: only ready when Redis responds."""
    up = await redis_is_up()
    if not up:
        return JSONResponse(status_code=503, content={"status": "not ready", "redis": "down"})
    return JSONResponse(content={"status": "ready", "redis": "up"})


@app.get("/metrics")
async def metrics() -> Response:
    """Prometheus scrape endpoint."""
    return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)
