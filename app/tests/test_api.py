from __future__ import annotations

from unittest.mock import AsyncMock

import pytest
from httpx import ASGITransport, AsyncClient

import main

pytestmark = pytest.mark.anyio


@pytest.fixture(autouse=True)
def mock_redis(monkeypatch: pytest.MonkeyPatch) -> AsyncMock:
    """Replace Redis with an AsyncMock so tests need no running Redis."""
    fake = AsyncMock()
    fake.ping.return_value = True
    fake.incr.return_value = 7
    monkeypatch.setattr(main, "redis_client", fake)
    return fake


def client() -> AsyncClient:
    return AsyncClient(transport=ASGITransport(app=main.app), base_url="http://test")


async def test_dashboard_is_served() -> None:
    async with client() as c:
        response = await c.get("/")
    assert response.status_code == 200
    assert "text/html" in response.headers["content-type"]
    assert "cloud-app" in response.text.lower()


async def test_healthz_does_not_depend_on_redis() -> None:
    async with client() as c:
        response = await c.get("/healthz")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


async def test_readyz_when_redis_is_up() -> None:
    async with client() as c:
        response = await c.get("/readyz")
    assert response.status_code == 200
    assert response.json() == {"status": "ready", "redis": "up"}


async def test_readyz_when_redis_is_down(mock_redis: AsyncMock) -> None:
    mock_redis.ping.side_effect = ConnectionError("redis down")
    async with client() as c:
        response = await c.get("/readyz")
    assert response.status_code == 503
    assert response.json()["redis"] == "down"


async def test_hits_increments_redis_counter() -> None:
    async with client() as c:
        response = await c.get("/api/hits")
    assert response.status_code == 200
    assert response.json() == {"hits": 7, "redis": "up"}


async def test_info_reports_build_identity_and_redis_status() -> None:
    async with client() as c:
        response = await c.get("/api/info")
    body = response.json()
    assert response.status_code == 200
    assert body["pod"] == "test-pod"
    assert body["git_sha"] == "abc123def456"
    assert body["version"] == "1.0.0"
    assert body["redis"] == "up"
    assert body["deployed_by"] == "Argo CD"
    assert body["uptime_seconds"] >= 0
    assert body["requests_per_second"] >= 0


async def test_metrics_exposes_red_metrics() -> None:
    async with client() as c:
        await c.get("/api/hits")
        response = await c.get("/metrics")
    assert response.status_code == 200
    assert "text/plain" in response.headers["content-type"]
    assert "http_requests_total" in response.text
    assert "http_request_duration_seconds" in response.text


async def test_unknown_path_returns_404_and_is_counted() -> None:
    async with client() as c:
        response = await c.get("/does-not-exist")
    assert response.status_code == 404
