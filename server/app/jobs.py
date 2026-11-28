"""Фоновая задача: штрафы за звонки, о которых телефон так и не сообщил, и отложенные тарифы."""

import asyncio
import logging
from datetime import datetime, timedelta

from sqlalchemy import select

from .config import Settings
from .db import Database
from .domain.account import apply_pending_tariff
from .domain.alarms import charge_missed_for_alarm
from .domain.rules import MISSED_AFTER
from .domain.summary import utc_now
from .models import Alarm, User

log = logging.getLogger("dorogoy_son.jobs")


async def run_due_jobs(db: Database, settings: Settings, now: datetime) -> dict:
    grace = timedelta(minutes=settings.sync_grace_minutes)
    charged = tariffs = 0
    async with db.sessions() as session:
        q = select(Alarm.id).where(Alarm.enabled.is_(True), Alarm.next_fire_at <= now - MISSED_AFTER - grace)
        ids = list((await session.execute(q)).scalars())
    for alarm_id in ids:
        async with db.sessions() as session, session.begin():
            charged += await charge_missed_for_alarm(session, alarm_id, now=now, grace=grace)
    async with db.sessions() as session, session.begin():
        users = (await session.execute(select(User).where(User.pending_tariff_from <= now))).scalars()
        for u in users:
            tariffs += apply_pending_tariff(u, now)
    return {"missed_charged": charged, "tariffs_applied": tariffs}


async def jobs_loop(db: Database, settings: Settings) -> None:
    while True:
        try:
            result = await run_due_jobs(db, settings, utc_now())
            if any(result.values()):
                log.info("jobs: %s", result)
        except Exception:  # задача не должна умирать из-за одной ошибки
            log.exception("jobs failed")
        await asyncio.sleep(settings.jobs_interval_seconds)
