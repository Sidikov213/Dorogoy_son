"""Деньги. Баланс никогда не хранится числом — это сумма неизменяемых записей."""

from datetime import datetime

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..models import LedgerEntry, User


async def lock_user(session: AsyncSession, user_id: str) -> User:
    """Блокировка строки пользователя на время операции с деньгами (Postgres: SELECT … FOR UPDATE).
    Два запроса одного человека не спишут штраф дважды и не перепутают номера чеков."""
    user = (await session.execute(select(User).where(User.id == user_id).with_for_update())).scalar_one()
    return user


async def balance(session: AsyncSession, user_id: str) -> int:
    q = select(func.coalesce(func.sum(LedgerEntry.delta), 0)).where(LedgerEntry.user_id == user_id)
    return int((await session.execute(q)).scalar_one())


async def has_topped_up(session: AsyncSession, user_id: str) -> bool:
    q = select(LedgerEntry.id).where(LedgerEntry.user_id == user_id, LedgerEntry.kind == "topup").limit(1)
    return (await session.execute(q)).first() is not None


async def find_by_key(session: AsyncSession, user_id: str, key: str) -> LedgerEntry | None:
    q = select(LedgerEntry).where(LedgerEntry.user_id == user_id, LedgerEntry.idempotency_key == key)
    return (await session.execute(q)).scalar_one_or_none()


async def append(
    session: AsyncSession,
    user: User,
    *,
    kind: str,
    delta: int,
    idempotency_key: str,
    occurred_at: datetime,
    now: datetime,
    action: str | None = None,
    alarm_id: str | None = None,
    fire_at: datetime | None = None,
    tariff: str | None = None,
    payment_id: str | None = None,
    source: str = "client",
) -> LedgerEntry:
    """Добавить запись. Вызывать под lock_user."""
    last = (await session.execute(select(func.max(LedgerEntry.no)).where(LedgerEntry.user_id == user.id))).scalar()
    entry = LedgerEntry(
        user_id=user.id,
        no=(last or 0) + 1,
        kind=kind,
        action=action,
        delta=delta,
        alarm_id=alarm_id,
        fire_at=fire_at,
        tariff=tariff,
        payment_id=payment_id,
        idempotency_key=idempotency_key,
        source=source,
        occurred_at=occurred_at,
        created_at=now,
    )
    session.add(entry)
    await session.flush()
    return entry
