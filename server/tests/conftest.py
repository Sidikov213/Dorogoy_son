import hashlib
import hmac
import json
import os
from datetime import UTC, datetime, timedelta

import pytest
from httpx import ASGITransport, AsyncClient

from app.api.deps import get_now
from app.config import Settings
from app.db import Database
from app.main import create_app

BOT_TOKEN = "123456:TEST-TOKEN"


class Clock:
    def __init__(self, t: datetime) -> None:
        self.t = t

    def __call__(self) -> datetime:
        return self.t

    def set_local(self, *args, tz_offset_h: int = 3) -> None:
        """Время по Москве (UTC+3) → UTC."""
        self.t = datetime(*args, tzinfo=UTC) - timedelta(hours=tz_offset_h)

    def advance(self, **kw) -> None:
        self.t += timedelta(**kw)


@pytest.fixture
def settings(tmp_path) -> Settings:
    return Settings(
        env="dev",
        # В CI тесты гоняются ещё и на PostgreSQL: DS_TEST_DATABASE_URL=postgresql+asyncpg://…
        database_url=os.environ.get("DS_TEST_DATABASE_URL") or f"sqlite+aiosqlite:///{tmp_path / 'test.db'}",
        jwt_secret="test-secret-test-secret-test-secret-42",
        telegram_bot_token=BOT_TOKEN,
        payments_webhook_secret="hook-secret",
        run_jobs=False,
    )


@pytest.fixture
async def db(settings):
    from app.db import Base

    d = Database(settings.database_url)
    async with d.engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
    await d.create_all()
    yield d
    await d.dispose()


@pytest.fixture
def clock() -> Clock:
    c = Clock(datetime(2026, 11, 27, 19, 0, tzinfo=UTC))  # пятница, 22:00 по Москве
    return c


@pytest.fixture
async def client(settings, db, clock):
    app = create_app(settings, db)
    app.dependency_overrides[get_now] = clock
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as c:
        yield c


class Api:
    """Тонкая обёртка: вход, онбординг, пополнение — чтобы тесты читались как сценарии."""

    def __init__(self, client: AsyncClient, settings: Settings) -> None:
        self.c = client
        self.settings = settings
        self.h: dict = {}

    async def login(self, telegram_id: int = 1001, name: str = "Саня"):
        r = await self.c.post("/api/v1/auth/dev", json={"telegram_id": telegram_id, "name": name})
        assert r.status_code == 200, r.text
        self.h = {"Authorization": f"Bearer {r.json()['token']}"}
        return r.json()

    async def get(self, path, **kw):
        return await self.c.get(f"/api/v1{path}", headers=self.h, **kw)

    async def post(self, path, json=None, **kw):
        return await self.c.post(f"/api/v1{path}", headers=self.h, json=json, **kw)

    async def patch(self, path, json=None):
        return await self.c.patch(f"/api/v1{path}", headers=self.h, json=json)

    async def put(self, path, json=None):
        return await self.c.put(f"/api/v1{path}", headers=self.h, json=json)

    async def delete(self, path):
        return await self.c.delete(f"/api/v1{path}", headers=self.h)

    async def onboard(self):
        qr = (await self.get("/me/qr")).json()["qr"]
        r = await self.post("/me/qr/confirm", {"raw": qr})
        assert r.status_code == 200, r.text
        return qr

    async def webhook(self, payment_id: str, status: str = "succeeded", secret: str | None = None):
        body = json.dumps({"payment_id": payment_id, "status": status}).encode()
        sig = hmac.new((secret or self.settings.payments_webhook_secret).encode(), body, hashlib.sha256).hexdigest()
        return await self.c.post(
            "/api/v1/webhooks/payments/mock", content=body, headers={"X-Signature": sig, "Content-Type": "application/json"}
        )

    async def top_up(self, rub: int, key: str | None = None):
        r = await self.post("/payments", {"amount_kop": rub * 100, "idempotency_key": key or f"topup-{rub}-xyz"})
        assert r.status_code == 201, r.text
        w = await self.webhook(r.json()["id"])
        assert w.status_code == 200, w.text
        return r.json()["id"]

    async def morning(self, alarm_id, action, at: datetime, key: str, qr: str | None = None):
        return await self.post(
            f"/alarms/{alarm_id}/morning",
            {"action": action, "occurred_at": at.isoformat(), "idempotency_key": key, "qr": qr},
        )

    async def balance(self) -> int:
        return (await self.get("/me")).json()["balance_kop"]


@pytest.fixture
async def api(client, settings) -> Api:
    return Api(client, settings)
