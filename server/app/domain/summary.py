"""Итоги месяца — как экран «Итоги» в приложении, но по местному времени пользователя."""

from dataclasses import dataclass, field
from datetime import UTC, datetime

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..models import LedgerEntry, User
from .rules import split, zone

_MARK = {"woke": 0, "snoozed": 1, "dismissed": 2, "missed": 2}
_MARK_NAME = {0: "clean", 1: "snoozed", 2: "gave_up"}


@dataclass
class MonthSummary:
    year: int
    month: int
    marks: dict[int, str] = field(default_factory=dict)
    counts: dict[str, int] = field(default_factory=dict)
    paid: int = 0
    shelter: int = 0
    service: int = 0
    store: int = 0
    clean_streak: int = 0


async def month_summary(session: AsyncSession, user: User, year: int, month: int) -> MonthSummary:
    tz = zone(user.timezone)
    q = select(LedgerEntry).where(LedgerEntry.user_id == user.id, LedgerEntry.kind == "morning")
    entries = list((await session.execute(q.order_by(LedgerEntry.occurred_at))).scalars())
    s = MonthSummary(year, month)
    by_day: dict = {}
    month_marks: dict[int, int] = {}
    for e in entries:
        local = e.occurred_at.astimezone(tz)
        mark = _MARK[e.action]
        key = local.date()
        by_day[key] = max(by_day.get(key, 0), mark)
        if local.year != year or local.month != month:
            continue
        s.counts[e.action] = s.counts.get(e.action, 0) + 1
        month_marks[local.day] = max(month_marks.get(local.day, 0), mark)
        amount = -e.delta
        if amount > 0:
            sp = split(amount)
            s.paid += amount
            s.shelter += sp.shelter
            s.service += sp.service
            s.store += sp.store
    s.marks = {day: _MARK_NAME[m] for day, m in sorted(month_marks.items())}
    streak = 0
    for day in sorted(by_day, reverse=True):
        if by_day[day] != 0:
            break
        streak += 1
    s.clean_streak = streak
    return s


def utc_now() -> datetime:
    return datetime.now(UTC)
