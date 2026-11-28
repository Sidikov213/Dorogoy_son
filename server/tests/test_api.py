"""Сценарии API от входа до утра. Время — московское (пользователь по умолчанию в Europe/Moscow)."""

import hashlib
import hmac
from datetime import UTC, datetime, timedelta

from app.jobs import run_due_jobs

from .conftest import BOT_TOKEN


def msk(*args) -> datetime:
    return datetime(*args, tzinfo=UTC) - timedelta(hours=3)


async def ready(api, rub: int = 300):
    """Вошёл, отсканировал распечатку, пополнил счёт."""
    await api.login()
    qr = await api.onboard()
    await api.top_up(rub)
    return qr


# ───────────────────────── вход ─────────────────────────


async def test_requires_token(client):
    r = await client.get("/api/v1/me")
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "unauthorized"


async def test_telegram_login_checks_signature(client, clock):
    fields = {"id": 42, "first_name": "Саня", "username": "sanya", "auth_date": int(clock.t.timestamp())}
    check = "\n".join(f"{k}={v}" for k, v in sorted(fields.items()))
    good = hmac.new(hashlib.sha256(BOT_TOKEN.encode()).digest(), check.encode(), hashlib.sha256).hexdigest()

    r = await client.post("/api/v1/auth/telegram", json={**fields, "hash": good})
    assert r.status_code == 200, r.text
    assert r.json()["user"]["name"] == "Саня"

    r = await client.post("/api/v1/auth/telegram", json={**fields, "first_name": "Мошенник", "hash": good})
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "invalid_telegram_login"

    clock.advance(days=2)
    r = await client.post("/api/v1/auth/telegram", json={**fields, "hash": good})
    assert r.json()["error"]["code"] == "telegram_login_expired"


async def test_same_telegram_user_same_account(api):
    a = await api.login(telegram_id=7)
    b = await api.login(telegram_id=7)
    assert a["user"]["id"] == b["user"]["id"]


# ───────────────────────── онбординг и деньги до будильника ─────────────────────────


async def test_new_user_has_no_gift_and_cannot_set_alarm(api):
    await api.login()
    me = (await api.get("/me")).json()
    assert me["balance_kop"] == 0
    assert me["onboarded"] is False
    assert me["alarms_blocked_reason"]

    r = await api.post("/alarms", {"hour": 7, "minute": 0})
    assert r.status_code == 403
    assert r.json()["error"]["code"] == "onboarding_required"

    r = await api.post("/me/qr/confirm", {"raw": "чужой"})
    assert r.json()["error"]["code"] == "wrong_qr"
    await api.onboard()

    r = await api.post("/alarms", {"hour": 7, "minute": 0})
    assert r.status_code == 402
    assert r.json()["error"]["code"] == "funds_required"


async def test_payment_credits_only_after_signed_webhook(api):
    await api.login()
    await api.onboard()
    r = await api.post("/payments", {"amount_kop": 30_000, "idempotency_key": "pay-0001"})
    pid = r.json()["id"]
    assert r.json()["status"] == "pending"
    assert await api.balance() == 0

    assert (await api.webhook(pid, secret="wrong")).status_code == 401
    assert await api.balance() == 0

    assert (await api.webhook(pid)).json()["status"] == "succeeded"
    assert (await api.webhook(pid)).json()["status"] == "succeeded"  # повтор уведомления
    assert await api.balance() == 30_000

    # Повтор запроса с тем же ключом — тот же платёж
    again = await api.post("/payments", {"amount_kop": 30_000, "idempotency_key": "pay-0001"})
    assert again.json()["id"] == pid

    r = await api.post("/payments", {"amount_kop": 50, "idempotency_key": "pay-0002"})
    assert r.json()["error"]["code"] == "bad_amount"


# ───────────────────────── будильники ─────────────────────────


async def test_create_alarm_schedules_in_user_timezone(api):
    await ready(api)
    r = await api.post("/alarms", {"hour": 7, "minute": 30, "days": [1, 2, 3, 4, 5], "label": "Зал"})
    assert r.status_code == 201, r.text
    a = r.json()
    assert a["days"] == [1, 2, 3, 4, 5]
    assert datetime.fromisoformat(a["next_fire_at"]) == msk(2026, 11, 30, 7, 30)

    await api.patch("/me", {"timezone": "Asia/Vladivostok"})
    a2 = (await api.get("/alarms")).json()[0]
    assert datetime.fromisoformat(a2["next_fire_at"]) == datetime(2026, 11, 29, 21, 30, tzinfo=UTC)


async def test_snooze_then_dismiss(api, clock):
    await ready(api)
    a = (await api.post("/alarms", {"hour": 7, "minute": 30, "days": [1, 2, 3, 4, 5, 6, 7]})).json()

    clock.t = msk(2026, 11, 28, 7, 20)
    early = await api.morning(a["id"], "snoozed", clock.t, "k-early-01")
    assert early.json()["error"]["code"] == "alarm_not_ringing"

    clock.t = msk(2026, 11, 28, 7, 30, 5)
    r = await api.morning(a["id"], "snoozed", clock.t, "k-snooze-01")
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["entry"]["delta_kop"] == -3_000
    assert body["entry"]["split"] == {"store_kop": 450, "shelter_kop": 1_785, "service_kop": 765}
    assert body["balance_kop"] == 27_000
    assert body["alarm"]["in_session"] is True
    assert datetime.fromisoformat(body["alarm"]["next_fire_at"]) == msk(2026, 11, 28, 7, 40, 5)

    # Повтор того же запроса (плохая связь утром) — без второго списания
    again = await api.morning(a["id"], "snoozed", clock.t, "k-snooze-01")
    assert again.json()["replayed"] is True
    assert await api.balance() == 27_000

    # Отложенный будильник нельзя выключить или удалить
    assert (await api.patch(f"/alarms/{a['id']}", {"enabled": False})).json()["error"]["code"] == "alarm_locked"
    assert (await api.delete(f"/alarms/{a['id']}")).status_code == 409

    clock.t = msk(2026, 11, 28, 7, 40, 10)
    r = await api.morning(a["id"], "dismissed", clock.t, "k-dismiss-01")
    assert r.json()["balance_kop"] == 22_000
    assert r.json()["alarm"]["in_session"] is False
    assert datetime.fromisoformat(r.json()["alarm"]["next_fire_at"]) == msk(2026, 11, 29, 7, 30)


async def test_woke_needs_own_qr_and_is_free(api, clock):
    qr = await ready(api)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0})).json()  # разовый
    clock.t = msk(2026, 11, 28, 7, 2)
    assert (await api.morning(a["id"], "woke", clock.t, "k-woke-bad", qr="DOROGOYSON:1:FAKE")).json()["error"][
        "code"
    ] == "wrong_qr"
    r = await api.morning(a["id"], "woke", clock.t, "k-woke-ok", qr=qr)
    assert r.status_code == 200
    assert r.json()["entry"]["delta_kop"] == 0
    assert r.json()["alarm"]["enabled"] is False
    assert await api.balance() == 30_000


async def test_cannot_pay_more_than_balance(api, clock):
    await ready(api, rub=300)
    await api.put("/me/tariff", {"tariff": "hard"})
    a = (await api.post("/alarms", {"hour": 7, "minute": 0})).json()
    clock.t = msk(2026, 11, 28, 7, 1)
    r = await api.morning(a["id"], "dismissed", clock.t, "k-poor-001")
    assert r.status_code == 402
    assert r.json()["error"]["code"] == "insufficient_funds"
    assert await api.balance() == 30_000
    # Отложить за 300 ₽ — хватает ровно
    assert (await api.morning(a["id"], "snoozed", clock.t, "k-poor-002")).json()["balance_kop"] == 0


async def test_thirty_minutes_window(api, clock):
    await ready(api)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0, "days": [6, 7]})).json()
    clock.t = msk(2026, 11, 28, 7, 35)
    late = await api.morning(a["id"], "snoozed", clock.t, "k-late-001")
    assert late.json()["error"]["code"] == "morning_expired"
    early_missed = await api.morning(a["id"], "missed", msk(2026, 11, 28, 7, 10), "k-miss-000")
    assert early_missed.json()["error"]["code"] == "too_early_for_missed"
    r = await api.morning(a["id"], "missed", msk(2026, 11, 28, 7, 30), "k-miss-001")
    assert r.json()["entry"]["delta_kop"] == -5_000
    assert r.json()["entry"]["action"] == "missed"


async def test_offline_event_arrives_late_with_original_time(api, clock):
    await ready(api)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0, "days": [6, 7]})).json()
    clock.t = msk(2026, 11, 28, 11, 0)  # телефон поймал сеть только к 11:00
    r = await api.morning(a["id"], "dismissed", msk(2026, 11, 28, 7, 3), "k-offline-1")
    assert r.status_code == 200, r.text
    assert datetime.fromisoformat(r.json()["entry"]["occurred_at"]) == msk(2026, 11, 28, 7, 3)


async def test_future_time_rejected(api, clock):
    await ready(api)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0})).json()
    clock.t = msk(2026, 11, 28, 7, 1)
    r = await api.morning(a["id"], "snoozed", clock.t + timedelta(minutes=10), "k-future-1")
    assert r.json()["error"]["code"] == "time_in_future"


async def test_same_key_other_action_conflicts(api, clock):
    await ready(api)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0, "days": [6, 7]})).json()
    clock.t = msk(2026, 11, 28, 7, 1)
    await api.morning(a["id"], "snoozed", clock.t, "k-same-key")
    r = await api.morning(a["id"], "dismissed", clock.t, "k-same-key")
    assert r.json()["error"]["code"] == "idempotency_conflict"


# ───────────────────────── сервер списывает сам ─────────────────────────


async def test_job_charges_silent_phone_after_grace_and_only_once(api, client, clock, db, settings):
    await ready(api, rub=500)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0, "days": [1, 2, 3, 4, 5, 6, 7]})).json()

    # Сб 07:00 звонок, телефон молчит. В 08:00 ещё рано: телефон может прислать событие позже.
    r = await run_due_jobs(db, settings, msk(2026, 11, 28, 8, 0))
    assert r["missed_charged"] == 0

    # Через 30 мин + 6 ч — списывает. Пропущены сб и вс: две записи.
    now = msk(2026, 11, 29, 14, 0)
    r = await run_due_jobs(db, settings, now)
    assert r["missed_charged"] == 2
    assert (await run_due_jobs(db, settings, now))["missed_charged"] == 0
    assert await api.balance() == 50_000 - 2 * 5_000

    clock.t = now
    alarm = (await api.get("/alarms")).json()[0]
    assert datetime.fromisoformat(alarm["next_fire_at"]) == msk(2026, 11, 30, 7, 0)

    # Опоздавшее событие за субботу уже не примут
    late = await api.morning(a["id"], "dismissed", msk(2026, 11, 28, 7, 5), "k-too-late")
    assert late.json()["error"]["code"] == "alarm_not_ringing"
    history = (await api.get("/ledger")).json()
    assert [e["source"] for e in history[:2]] == ["server", "server"]


async def test_debt_blocks_new_alarms(api, clock, db, settings):
    await ready(api, rub=100)
    await api.put("/me/tariff", {"tariff": "hard"})
    a = (await api.post("/alarms", {"hour": 7, "minute": 0, "days": [6, 7]})).json()
    await run_due_jobs(db, settings, msk(2026, 11, 28, 14, 0))
    clock.t = msk(2026, 11, 28, 14, 0)
    me = (await api.get("/me")).json()
    assert me["balance_kop"] == 10_000 - 50_000
    assert "долг 400" in me["alarms_blocked_reason"]
    assert (await api.post("/alarms", {"hour": 8, "minute": 0})).status_code == 402
    # Выключить существующий можно
    assert (await api.patch(f"/alarms/{a['id']}", {"enabled": False})).json()["enabled"] is False


# ───────────────────────── тариф, QR, итоги ─────────────────────────


async def test_cheaper_tariff_waits_for_monday(api, clock, db, settings):
    await ready(api)
    me = (await api.put("/me/tariff", {"tariff": "serious"})).json()
    assert me["tariff"] == "serious"
    me = (await api.put("/me/tariff", {"tariff": "soft"})).json()
    assert me["tariff"] == "serious"
    assert me["pending_tariff"] == "soft"
    assert datetime.fromisoformat(me["pending_tariff_from"]) == msk(2026, 11, 30, 0, 0)
    clock.t = msk(2026, 11, 30, 0, 1)
    me = (await api.get("/me")).json()
    assert me["tariff"] == "soft"
    assert me["prices"] == {"snooze_kop": 3_000, "dismiss_kop": 5_000}


async def test_qr_regeneration_needs_scan(api):
    old = await ready(api)
    new = (await api.post("/me/qr/regenerate")).json()["pending_qr"]
    assert new and new != old
    assert (await api.get("/me/qr")).json()["qr"] == old  # старый работает до скана
    assert (await api.post("/me/qr/regenerate/confirm", {"raw": old})).json()["error"]["code"] == "wrong_qr"
    r = await api.post("/me/qr/regenerate/confirm", {"raw": new})
    assert r.json()["qr"] == new
    assert r.json()["pending_qr"] is None


async def test_summary_and_ledger(api, clock):
    qr = await ready(api)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0, "days": [6, 7]})).json()
    clock.t = msk(2026, 11, 28, 7, 1)
    await api.morning(a["id"], "snoozed", clock.t, "k-sum-0001")
    clock.t = msk(2026, 11, 28, 7, 11, 30)
    await api.morning(a["id"], "woke", clock.t, "k-sum-0002", qr=qr)
    clock.t = msk(2026, 11, 29, 7, 2)
    await api.morning(a["id"], "dismissed", clock.t, "k-sum-0003")

    s = (await api.get("/summary", params={"year": 2026, "month": 11})).json()
    assert s["marks"] == {"28": "snoozed", "29": "gave_up"}
    assert s["counts"] == {"snoozed": 1, "woke": 1, "dismissed": 1}
    assert s["paid_kop"] == 8_000
    assert s["shelter_kop"] == 1_785 + 2_975
    assert s["clean_streak"] == 0

    led = (await api.get("/ledger")).json()
    assert [e["no"] for e in led] == [4, 3, 2, 1]
    assert led[-1]["kind"] == "topup"
    assert (await api.get("/ledger", params={"before_no": 3})).json()[0]["no"] == 2


async def test_validation_error_format(api):
    await ready(api)
    r = await api.post("/alarms", {"hour": 25, "minute": 0, "days": [8]})
    assert r.status_code == 422
    body = r.json()["error"]
    assert body["code"] == "validation_error"
    assert "hour" in body["fields"]


async def test_concurrent_snoozes_charge_once(api, clock):
    """Две кнопки «отложить» одновременно (двойной тап, повтор с другого экрана) — списание одно."""
    import asyncio

    await ready(api)
    a = (await api.post("/alarms", {"hour": 7, "minute": 0, "days": [6, 7]})).json()
    clock.t = msk(2026, 11, 28, 7, 1)
    results = await asyncio.gather(
        *(api.morning(a["id"], "snoozed", clock.t, f"k-race-{i:04d}") for i in range(5)), return_exceptions=True
    )
    codes = sorted(r.status_code for r in results if not isinstance(r, BaseException))
    assert codes.count(200) == 1, codes
    assert await api.balance() == 30_000 - 3_000
