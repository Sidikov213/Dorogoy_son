"""Демо-данные для разработки: 10 человек, три месяца утр, пополнения, фонд и перечисления.

    python scripts/seed_dev.py            # база из DS_DATABASE_URL (только SQLite и DS_ENV=dev)

Всё идёт через настоящее API с подменённым временем — те же проверки, что у живых запросов.
Существующая база стирается.
"""

import asyncio
import hashlib
import hmac
import json
import random
import sys
from datetime import UTC, date, datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from httpx import ASGITransport, AsyncClient  # noqa: E402

from app.api.deps import get_now  # noqa: E402
from app.config import get_settings  # noqa: E402
from app.db import Base, Database  # noqa: E402
from app.domain import funds, reports  # noqa: E402
from app.domain.funds import FundIn, PayoutIn, valid_inn  # noqa: E402
from app.domain.rules import zone  # noqa: E402
from app.main import create_app  # noqa: E402

MSK = zone("Europe/Moscow")
START = datetime(2026, 9, 1, 9, 0, tzinfo=MSK)

# имя, username, будильник (час, минута, дни), склонность: встать / отложить / выключить / проспать, день прихода
PEOPLE = [
    ("Саня Котов", "sanya_k", (7, 0, [1, 2, 3, 4, 5]), (0.55, 0.25, 0.12, 0.08), 0),
    ("Ира Белова", "ira_wakes", (6, 30, [1, 2, 3, 4, 5, 6, 7]), (0.8, 0.12, 0.05, 0.03), 2),
    ("Тимур Алиев", "timur_a", (7, 30, [1, 2, 3, 4, 5]), (0.35, 0.3, 0.2, 0.15), 9),
    ("Даша Миронова", "dasha_m", (8, 0, [1, 2, 3, 4, 5]), (0.7, 0.2, 0.06, 0.04), 15),
    ("Рустам Гаджиев", "rustam05", (6, 45, [1, 2, 3, 4, 5, 6]), (0.6, 0.2, 0.1, 0.1), 23),
    ("Лиза Орлова", None, (7, 15, [1, 2, 3, 4, 5]), (0.5, 0.3, 0.12, 0.08), 34),
    ("Миша Гусев", "gusev", (9, 0, [6, 7]), (0.3, 0.3, 0.2, 0.2), 47),
    ("Аня Ким", "anya_kim", (7, 0, [1, 2, 3, 4, 5]), (0.75, 0.15, 0.06, 0.04), 61),
    ("Олег Смирнов", "oleg_s", (6, 0, [1, 2, 3, 4, 5]), (0.2, 0.25, 0.15, 0.4), 70),
    ("Катя Волкова", "katya_v", (7, 45, [1, 2, 3, 4, 5]), (0.65, 0.2, 0.1, 0.05), 84),
]


class Clock:
    t = START.astimezone(UTC)

    def __call__(self) -> datetime:
        return self.t


def inn_for(prefix9: str) -> str:
    return next(prefix9 + str(d) for d in range(10) if valid_inn(prefix9 + str(d)))


async def main() -> None:
    settings = get_settings()
    if not settings.is_dev or not settings.database_url.startswith("sqlite"):
        raise SystemExit("Только для разработки: DS_ENV=dev и база SQLite")
    settings.run_jobs = False
    settings.jwt_ttl_days = 365  # токены выдаются задним числом, а PyJWT проверяет срок по настоящим часам
    db = Database(settings.database_url)
    async with db.engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
    await db.create_all()

    clock = Clock()
    app = create_app(settings, db)
    app.dependency_overrides[get_now] = clock
    rnd = random.Random(20261128)
    end = datetime.now(UTC) - timedelta(minutes=5)

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://seed") as c:
        seq = 0

        def key(prefix: str) -> str:
            nonlocal seq
            seq += 1
            return f"{prefix}-{seq:06d}"

        async def top_up(h: dict, rub: int, confirm: bool = True) -> None:
            p = (await c.post("/api/v1/payments", headers=h, json={"amount_kop": rub * 100, "idempotency_key": key("pay")})).json()
            if confirm is None:
                return
            body = json.dumps({"payment_id": p["id"], "status": "succeeded" if confirm else "canceled"}).encode()
            sig = hmac.new(settings.payments_webhook_secret.encode(), body, hashlib.sha256).hexdigest()
            r = await c.post(
                "/api/v1/webhooks/payments/mock", content=body, headers={"X-Signature": sig, "Content-Type": "application/json"}
            )
            r.raise_for_status()

        people = []
        for i, (name, username, (hh, mm, days), habits, joined) in enumerate(PEOPLE):
            clock.t = (START + timedelta(days=joined, hours=rnd.randint(0, 10))).astimezone(UTC)
            if clock.t > end:
                continue
            r = await c.post("/api/v1/auth/dev", json={"telegram_id": 380_000_100 + i * 7919, "name": name, "username": username})
            h = {"Authorization": f"Bearer {r.json()['token']}"}
            qr = (await c.get("/api/v1/me/qr", headers=h)).json()["qr"]
            (await c.post("/api/v1/me/qr/confirm", headers=h, json={"raw": qr})).raise_for_status()
            if i % 4 == 2:
                (await c.put("/api/v1/me/tariff", headers=h, json={"tariff": "serious"})).raise_for_status()
            await top_up(h, rnd.choice([300, 500, 500, 1000]))
            a = (await c.post("/api/v1/alarms", headers=h, json={"hour": hh, "minute": mm, "days": days})).json()
            people.append({"h": h, "qr": qr, "alarm": a["id"], "habits": habits, "lazy_payer": i == 8})

        # Утра: идём по звонкам в порядке времени
        while True:
            due = []
            for p in people:
                alarms = (await c.get("/api/v1/alarms", headers=p["h"])).json()
                fire = alarms[0]["next_fire_at"] if alarms else None
                if fire:
                    due.append((datetime.fromisoformat(fire), p))
            due = [(f, p) for f, p in due if f + timedelta(minutes=40) < end]
            if not due:
                break
            fire, p = min(due, key=lambda x: x[0])
            woke, snooze, dismiss, _ = p["habits"]
            roll = rnd.random()
            at = fire + timedelta(minutes=rnd.randint(0, 4), seconds=rnd.randint(0, 59))
            clock.t = at
            if roll < woke:
                action = "woke"
            elif roll < woke + snooze:
                action = "snoozed"
            elif roll < woke + snooze + dismiss:
                action = "dismissed"
            else:
                action = "missed"
                at = fire + timedelta(minutes=31)
                clock.t = at + timedelta(minutes=rnd.randint(1, 50))
            body = {"action": action, "occurred_at": at.isoformat(), "idempotency_key": key("m"), "qr": p["qr"]}
            r = await c.post(f"/api/v1/alarms/{p['alarm']}/morning", headers=p["h"], json=body)
            if r.status_code == 402:  # не хватает на «отложить» — остаётся встать
                body |= {"action": "woke", "idempotency_key": key("m")}
                r = await c.post(f"/api/v1/alarms/{p['alarm']}/morning", headers=p["h"], json=body)
            r.raise_for_status()
            if body["action"] == "snoozed":
                clock.t = at + timedelta(minutes=10, seconds=20)
                body = {
                    "action": "woke" if rnd.random() < 0.7 else "dismissed",
                    "occurred_at": clock.t.isoformat(),
                    "idempotency_key": key("m"),
                    "qr": p["qr"],
                }
                r = await c.post(f"/api/v1/alarms/{p['alarm']}/morning", headers=p["h"], json=body)
                if r.status_code == 402:
                    body |= {"action": "woke", "idempotency_key": key("m")}
                    r = await c.post(f"/api/v1/alarms/{p['alarm']}/morning", headers=p["h"], json=body)
                r.raise_for_status()
            balance = (await c.get("/api/v1/me", headers=p["h"])).json()["balance_kop"]
            if balance < 15_000 and not p["lazy_payer"] and rnd.random() < 0.6:
                clock.t = at + timedelta(hours=rnd.randint(8, 13))
                if clock.t < end:
                    await top_up(p["h"], rnd.choice([300, 500, 1000]))

        # Пара незавершённых платежей для страницы «Платежи»
        clock.t = end - timedelta(hours=3)
        await top_up(people[2]["h"], 500, confirm=None)
        await top_up(people[5]["h"], 300, confirm=False)

    # Фонд и перечисления за закрытые месяцы — 3-го числа следующего месяца
    async with db.sessions() as s:
        clock.t = datetime(2026, 9, 1, 12, 0, tzinfo=MSK).astimezone(UTC)
        fund = await funds.create_fund(
            s,
            FundIn(
                name="Приют «Тёплый нос»",
                inn=inn_for("057201234"),
                url="https://teplyi-nos.example",
                details="Банк: …\nБИК: …\nР/с: …\nНазначение: Пожертвование на уставную деятельность, без НДС",
                note="Договор пожертвования от 1 сентября. Пример для разработки.",
            ),
            clock.t,
        )
        for (y, m), n in (((2026, 9), 41), ((2026, 10), 58)):
            pay_day = datetime(y + (m == 12), m % 12 + 1, 3, 11, 0, tzinfo=MSK).astimezone(UTC)
            if pay_day > end:
                continue
            report = await reports.funds_report(s, MSK, pay_day)
            row = report.row((y, m))
            if row and row.remaining > 0:
                await funds.record_payout(
                    s,
                    PayoutIn(fund.id, f"{y:04d}-{m:02d}", f"{row.remaining / 100:.2f}", date.isoformat(pay_day.astimezone(MSK).date()), str(n), ""),
                    MSK,
                    pay_day,
                )
        await s.commit()
    await db.dispose()
    print(f"Готово: {len(people)} человек, база {settings.database_url}")


if __name__ == "__main__":
    asyncio.run(main())
