"""Модели БД → ответы API."""

from datetime import datetime

from sqlalchemy.ext.asyncio import AsyncSession

from ..domain import ledger
from ..domain.alarms import effective_tariff, funds_block_reason, is_ringing, lock_reason
from ..domain.rules import mask_to_days, prices, split
from ..models import Alarm, LedgerEntry, Payment, User
from ..schemas import AlarmOut, LedgerOut, MeOut, PaymentOut, PricesOut, SplitOut, UserOut


def user_out(u: User) -> UserOut:
    return UserOut(id=u.id, name=u.name, username=u.username)


def alarm_out(a: Alarm, now: datetime) -> AlarmOut:
    return AlarmOut(
        id=a.id,
        hour=a.hour,
        minute=a.minute,
        days=mask_to_days(a.days_mask),
        label=a.label,
        enabled=a.enabled,
        next_fire_at=a.next_fire_at,
        snooze_count=a.snooze_count,
        in_session=a.session_started_at is not None,
        ringing=is_ringing(a, now),
        locked_reason=lock_reason(a, now),
    )


def ledger_out(e: LedgerEntry) -> LedgerOut:
    amount = abs(e.delta)
    sp = split(amount) if e.kind == "morning" and amount > 0 else None
    return LedgerOut(
        id=e.id,
        no=e.no,
        kind=e.kind,
        action=e.action,
        amount_kop=amount,
        delta_kop=e.delta,
        alarm_id=e.alarm_id,
        tariff=e.tariff,
        split=SplitOut(store_kop=sp.store, shelter_kop=sp.shelter, service_kop=sp.service) if sp else None,
        source=e.source,
        occurred_at=e.occurred_at,
    )


async def me_out(session: AsyncSession, u: User, now: datetime) -> MeOut:
    tariff = effective_tariff(u, now)
    snooze, dismiss = prices(tariff)
    pending = u.pending_tariff if tariff != u.pending_tariff else None
    return MeOut(
        id=u.id,
        name=u.name,
        username=u.username,
        timezone=u.timezone,
        tariff=tariff,
        prices=PricesOut(snooze_kop=snooze, dismiss_kop=dismiss),
        pending_tariff=pending,
        pending_tariff_from=u.pending_tariff_from if pending else None,
        onboarded=u.onboarded_at is not None,
        balance_kop=await ledger.balance(session, u.id),
        has_topped_up=await ledger.has_topped_up(session, u.id),
        alarms_blocked_reason=await funds_block_reason(session, u),
    )


def payment_out(p: Payment) -> PaymentOut:
    return PaymentOut(
        id=p.id,
        amount_kop=p.amount,
        status=p.status,
        provider=p.provider,
        # У заглушки страницы оплаты нет (подтверждение — вебхуком или dev-confirm);
        # ЮKassa/RuStore вернут сюда свою ссылку на оплату.
        confirmation_url=None,
        created_at=p.created_at,
        confirmed_at=p.confirmed_at,
    )
