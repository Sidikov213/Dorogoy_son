"""Админка: вход, защита форм, отчёт для фондов, перечисления, страницы."""

import re
from datetime import timedelta

import pytest
from httpx import ASGITransport, AsyncClient

from app.config import Settings
from app.db import Database
from app.domain import reports
from app.domain.funds import parse_rub, valid_inn
from app.domain.rules import zone
from app.main import create_app

from .test_api import msk, ready

PASSWORD = "correct-horse-battery-staple"
NBSP = " "


@pytest.fixture
def settings(settings) -> Settings:
    """Как в conftest, но с включённой админкой."""
    settings.admin_password = PASSWORD
    return settings


def inn_for(prefix9: str) -> str:
    return next(prefix9 + str(d) for d in range(10) if valid_inn(prefix9 + str(d)))


class Admin:
    def __init__(self, client: AsyncClient) -> None:
        self.c = client

    async def login(self, password: str = PASSWORD, next: str = "/admin"):
        return await self.c.post("/admin/login", data={"login": "admin", "password": password, "next": next})

    async def csrf(self, path: str = "/admin/funds") -> str:
        r = await self.c.get(path)
        assert r.status_code == 200, r.text
        return re.search(r'name="csrf" value="([0-9a-f]+)"', r.text).group(1)

    async def post(self, path: str, data: dict, **kw):
        return await self.c.post(path, data={"csrf": await self.csrf(), **data}, **kw)


@pytest.fixture
async def admin(client) -> Admin:
    a = Admin(client)
    r = await a.login()
    assert r.status_code == 303, r.text
    return a


# ───────────────────────── вход ─────────────────────────


async def test_admin_is_off_without_password(tmp_path):
    s = Settings(env="dev", database_url=f"sqlite+aiosqlite:///{tmp_path / 'off.db'}", run_jobs=False)
    db = Database(s.database_url)
    await db.create_all()
    async with AsyncClient(transport=ASGITransport(app=create_app(s, db)), base_url="http://test") as c:
        assert (await c.get("/admin")).status_code == 404
        assert (await c.post("/admin/login", data={"login": "admin", "password": ""})).status_code == 404
    await db.dispose()


async def test_pages_need_login(client):
    r = await client.get("/admin/funds?pay=2026-11")
    assert r.status_code == 303
    assert r.headers["location"] == "/admin/login?next=/admin/funds?pay=2026-11"
    assert (await client.get("/admin/login")).status_code == 200


async def test_login_sets_session_and_pages_render(client):
    a = Admin(client)
    r = await a.login()
    assert r.status_code == 303 and r.headers["location"] == "/admin"
    cookie = r.headers["set-cookie"]
    assert "HttpOnly" in cookie and "Path=/admin" in cookie and "samesite=lax" in cookie.lower()
    for path, text in [
        ("/admin", "Перечислить приютам"),
        ("/admin/funds", "Осталось перечислить приютам"),
        ("/admin/users", "Пользователи"),
        ("/admin/payments", "Платежи"),
    ]:
        page = await client.get(path)
        assert page.status_code == 200, path
        assert text in page.text
        assert "frame-ancestors 'none'" in page.headers["content-security-policy"]
        assert page.headers["cache-control"] == "no-store"
    assert (await client.get("/admin/icon-64.png")).headers["content-type"] == "image/png"


async def test_wrong_password_then_pause(client, clock):
    a = Admin(client)
    for _ in range(5):
        r = await a.login("nope")
        assert r.status_code == 401 and "Неверный логин или пароль" in r.text
    r = await a.login()
    assert r.status_code == 429 and "Слишком много попыток" in r.text
    clock.advance(minutes=16)
    assert (await a.login()).status_code == 303


async def test_next_cannot_leave_admin(client):
    a = Admin(client)
    for bad in ("//evil.example/x", "https://evil.example", "/api/v1/me"):
        r = await a.login(next=bad)
        assert r.headers["location"] == "/admin"
    r = await a.login(next="/admin/users?q=1")
    assert r.headers["location"] == "/admin/users?q=1"


async def test_session_ends_on_expiry_and_password_change(client, admin, clock, settings):
    assert (await client.get("/admin")).status_code == 200
    clock.advance(hours=settings.admin_session_hours + 1)
    assert (await client.get("/admin")).status_code == 303
    clock.advance(hours=-(settings.admin_session_hours + 1))
    assert (await client.get("/admin")).status_code == 200
    settings.admin_password = PASSWORD + "-new"
    assert (await client.get("/admin")).status_code == 303


async def test_forms_need_csrf_and_same_origin(client, admin):
    data = {"name": "Приют «Хвост»", "inn": "", "url": "", "details": "", "note": "", "active": "1"}
    r = await client.post("/admin/funds", data=data)
    assert r.status_code == 403 and "Форма устарела" in r.text
    r = await admin.post("/admin/funds", data, headers={"Origin": "https://evil.example"})
    assert r.status_code == 403
    r = await admin.post("/admin/funds", data, headers={"Origin": "http://test"})
    assert r.status_code == 303
    r = await admin.post("/admin/logout", {})
    assert r.status_code == 303
    assert (await client.get("/admin")).status_code == 303


# ───────────────────────── деньги для фондов ─────────────────────────


async def make_month_with_debt(api, clock):
    """Ноябрь: пополнил 100 ₽, штрафов на 150 ₽ (50 — в долг). Декабрь: пополнил ещё 100 ₽ — долг погашен."""
    await ready(api, rub=100)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0, "days": [1, 2, 3, 4, 5, 6, 7]})).json()
    clock.t = msk(2026, 11, 28, 7, 3)
    assert (await api.morning(a["id"], "dismissed", clock.t, "dismiss-28")).status_code == 200
    for day in (29, 30):
        clock.t = msk(2026, 11, day, 7, 40)
        assert (await api.morning(a["id"], "missed", msk(2026, 11, day, 7, 31), f"missed-{day}")).status_code == 200
    assert await api.balance() == -5_000
    clock.t = msk(2026, 12, 2, 13, 0)
    await api.top_up(100, key="topup-dec")
    return a


async def test_report_counts_debt_when_it_is_repaid(api, clock, db, settings):
    await make_month_with_debt(api, clock)
    async with db.sessions() as s:
        r = await reports.funds_report(s, zone("Europe/Moscow"), clock.t)
    nov, dec = r.row((2026, 11)), r.row((2026, 12))
    assert (nov.topups, nov.fines, nov.paid) == (10_000, 15_000, 10_000)
    assert (nov.store, nov.shelter, nov.service) == (1_500, 5_950, 2_550)
    assert (dec.topups, dec.fines, dec.paid) == (10_000, 0, 5_000)
    assert dec.shelter == 2_975
    assert r.current == (2026, 12) and r.months[0].period == (2026, 12)
    assert r.shelter_total == 8_925 and r.outstanding == 8_925


async def test_payout_flow(api, client, clock):
    await make_month_with_debt(api, clock)
    admin = Admin(client)
    await admin.login()  # после перевода часов: прежняя сессия истекла бы

    bad = await admin.post("/admin/funds", {"name": "Х", "inn": "1234567890", "url": "ftp://x", "active": "1"})
    assert bad.status_code == 422
    assert "Название — от 2 до 200 символов" in bad.text and "ИНН не сходится" in bad.text
    inn = inn_for("770708389")
    ok = await admin.post(
        "/admin/funds",
        {"name": "Приют «Хвост»", "inn": inn, "url": "https://hvost.example", "details": "БИК 044525225", "active": "1"},
    )
    assert ok.status_code == 303
    page = (await client.get("/admin/funds?pay=2026-11")).text
    fund_id = re.search(r'<option value="([0-9a-f-]{36})" selected>Приют «Хвост»', page).group(1)
    assert f'value="59,50"' in page  # к перечислению за ноябрь подставилось само
    assert f"89,25{NBSP}₽" in page

    def payout(**kw):
        return {"fund_id": fund_id, "period": "2026-11", "amount": "59,50", "paid_on": "2026-12-02", "reference": "17", "note": ""} | kw

    r = await admin.post("/admin/payouts", payout(amount="ноль", paid_on="2026-12-09", period="2027-01"))
    assert r.status_code == 422
    for msg in ("Сумма в рублях", "Дата из будущего", "Месяц из будущего"):
        assert msg in r.text
    r = await admin.post("/admin/payouts", payout())
    assert r.status_code == 303
    page = (await client.get("/admin/funds")).text
    assert "Перечисление записано" not in page  # сообщение только после редиректа с ?ok=
    assert f"29,75{NBSP}₽" in page and "закрыт" in page
    csv = (await client.get("/admin/funds/report.csv")).text
    assert "2026-11;150,00;100,00;15,00;59,50;25,50;59,50;0,00" in csv
    assert "2026-12;0,00;50,00;7,50;29,75;12,75;0,00;29,75" in csv

    payout_id = re.search(r'action="/admin/payouts/([0-9a-f-]{36})/cancel"', page).group(1)
    assert (await admin.post(f"/admin/payouts/{payout_id}/cancel", {})).status_code == 303
    page = (await client.get("/admin/funds")).text
    assert f"89,25{NBSP}₽" in page and "отменено" in page

    r = await admin.post(f"/admin/funds/{fund_id}", {"name": "Приют «Хвост»", "inn": inn, "url": "", "active": ""})
    assert r.status_code == 303
    assert "не действует" in (await client.get("/admin/funds")).text


async def test_users_search_and_card(api, client, clock):
    await make_month_with_debt(api, clock)
    await Admin(client).login()
    await client.post("/api/v1/auth/dev", json={"telegram_id": 2002, "name": "Ира", "username": "ira_wakes"})
    found = (await client.get("/admin/users?q=@ira_w")).text
    assert "Ира" in found and "Саня" not in found
    found = (await client.get("/admin/users?q=1001")).text
    assert "Саня" in found and "Ира" not in found
    user_id = re.search(r'href="/admin/users/([0-9a-f-]{36})"', found).group(1)
    card = await client.get(f"/admin/users/{user_id}")
    assert card.status_code == 200
    assert f"50{NBSP}₽" in card.text and "Не подтвердил" in card.text and "Каждый день" in card.text
    assert (await client.get("/admin/users/nope")).status_code == 404
    pays = (await client.get("/admin/payments?status=succeeded")).text
    assert pays.count('class="chip good">Оплачен<') == 2
    assert "Ждут оплаты" in pays
    overview = (await client.get("/admin")).text
    assert "Не подтвердил" in overview and f"89,25{NBSP}₽" in overview


# ───────────────────────── мелочи ─────────────────────────


def test_parse_rub():
    assert parse_rub("29 750,50") == 2_975_050
    assert parse_rub("29750.5") == 2_975_050
    assert parse_rub(f"1{NBSP}000 ₽") == 100_000
    assert parse_rub("12 руб.") == 1_200
    for bad in ("", "-5", "1,234", "abc", "1.2.3"):
        assert parse_rub(bad) is None


def test_inn_checksum():
    assert valid_inn("7707083893")  # контрольная цифра сходится
    assert not valid_inn("7707083894")
    assert not valid_inn("12345")
    assert valid_inn("500100732259")  # 12 цифр, обе контрольные сходятся
    assert not valid_inn("500100732258")


def test_prod_refuses_weak_admin_password():
    base = dict(
        env="prod",
        jwt_secret="x" * 40,
        payments_webhook_secret="y" * 40,
        telegram_bot_token="1:abc",
        database_url="postgresql+asyncpg://u:p@db/ds",
    )
    with pytest.raises(RuntimeError, match="DS_ADMIN_PASSWORD"):
        Settings(**base, admin_password="short").check_for_prod()
    Settings(**base, admin_password="").check_for_prod()
    Settings(**base, admin_password="a-long-enough-password").check_for_prod()


def test_session_hours_default_is_short():
    assert Settings().admin_session_hours <= 24
    assert timedelta(hours=Settings().admin_session_hours) <= timedelta(days=1)
