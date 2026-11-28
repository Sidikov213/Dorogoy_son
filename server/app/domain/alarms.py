"""Будильники и утро. Логика повторяет приложение (lib/state/app_state.dart), но время и деньги — серверные.

Утро одного звонка закрывается ровно одной записью в журнале (уникальность alarm_id + fire_at):
- «встал» — 0 ₽, только со своим QR;
- «ещё 10 минут» — штраф по тарифу, звонок переносится на +10 минут (это уже новый звонок);
- «выключить» — штраф по тарифу;
- «не подтвердил» — штраф как за «выключить». Его присылает телефон через 30 минут, а если телефон
  молчит дольше sync_grace (выключен, нет сети, приложение удалено) — списывает сервер сам.

Телефон может прислать события позже, чем они случились (не было сети). Сервер принимает их с
исходным временем, если они относятся к текущему звонку будильника, и закрывает звонки по порядку.
"""

from dataclasses import dataclass
from datetime import datetime, timedelta

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..errors import ApiError
from ..models import Alarm, LedgerEntry, User
from . import ledger
from .rules import MISSED_AFTER, SNOOZE, days_to_mask, next_occurrence, prices, zone


def effective_tariff(user: User, at: datetime) -> str:
    if user.pending_tariff and user.pending_tariff_from and at >= user.pending_tariff_from:
        return user.pending_tariff
    return user.tariff


def is_ringing(a: Alarm, now: datetime) -> bool:
    """Звонит или прозвонил и ждёт решения (до того, как его закроют)."""
    return a.enabled and a.next_fire_at is not None and a.next_fire_at <= now


def lock_reason(a: Alarm, now: datetime) -> str | None:
    if is_ringing(a, now):
        return "Будильник звонит. Сначала реши, что с ним делать."
    if a.session_started_at is not None:
        return "Будильник отложен. Менять его можно после подъёма."
    return None


async def funds_block_reason(session: AsyncSession, user: User) -> str | None:
    """Без денег на счёте будильник не ставится: штрафу не с чего списаться."""
    if not await ledger.has_topped_up(session, user.id):
        return "Сначала пополни счёт: штрафы списываются с баланса, без денег будильник не поставить."
    bal = await ledger.balance(session, user.id)
    if bal <= 0:
        return f"На счёте {'долг ' + str(-bal // 100) if bal < 0 else '0'} ₽. Пополни счёт, чтобы ставить будильники."
    return None


async def _require_funds(session: AsyncSession, user: User) -> None:
    reason = await funds_block_reason(session, user)
    if reason:
        raise ApiError(402, "funds_required", reason)


def _require_unlocked(a: Alarm, now: datetime) -> None:
    reason = lock_reason(a, now)
    if reason:
        raise ApiError(409, "alarm_locked", reason)


def _require_onboarded(user: User) -> None:
    if user.onboarded_at is None:
        raise ApiError(403, "onboarding_required", "Сначала отсканируй распечатанный QR-код.")


async def get_alarm(session: AsyncSession, user: User, alarm_id: str) -> Alarm:
    a = await session.get(Alarm, alarm_id)
    if a is None or a.user_id != user.id:
        raise ApiError(404, "alarm_not_found", "Будильник не найден")
    return a


async def list_alarms(session: AsyncSession, user: User) -> list[Alarm]:
    q = select(Alarm).where(Alarm.user_id == user.id).order_by(Alarm.hour, Alarm.minute, Alarm.created_at)
    return list((await session.execute(q)).scalars())


async def create_alarm(
    session: AsyncSession, user: User, *, hour: int, minute: int, days: list[int], label: str, now: datetime
) -> Alarm:
    _require_onboarded(user)
    await _require_funds(session, user)
    mask = days_to_mask(days)
    a = Alarm(
        user_id=user.id,
        hour=hour,
        minute=minute,
        days_mask=mask,
        label=label.strip(),
        enabled=True,
        next_fire_at=next_occurrence(hour, minute, mask, now, zone(user.timezone)),
        created_at=now,
        updated_at=now,
    )
    session.add(a)
    await session.flush()
    return a


async def update_alarm(session: AsyncSession, user: User, a: Alarm, changes: dict, now: datetime) -> Alarm:
    _require_unlocked(a, now)
    will_be_enabled = changes.get("enabled", a.enabled)
    reschedule = (will_be_enabled and not a.enabled) or any(k in changes for k in ("hour", "minute", "days"))
    if will_be_enabled and reschedule:
        await _require_funds(session, user)
    if "hour" in changes:
        a.hour = changes["hour"]
    if "minute" in changes:
        a.minute = changes["minute"]
    if "days" in changes:
        a.days_mask = days_to_mask(changes["days"])
    if "label" in changes:
        a.label = changes["label"].strip()
    if "enabled" in changes:
        a.enabled = changes["enabled"]
    if not a.enabled:
        a.next_fire_at = None
    elif reschedule or a.next_fire_at is None:
        a.next_fire_at = next_occurrence(a.hour, a.minute, a.days_mask, now, zone(user.timezone))
    a.updated_at = now
    await session.flush()
    return a


async def delete_alarm(session: AsyncSession, a: Alarm, now: datetime) -> None:
    _require_unlocked(a, now)
    await session.delete(a)
    await session.flush()


def _close_morning(a: Alarm, user: User, after: datetime, now: datetime) -> None:
    """Утро закрыто: повторяющийся — на следующий звонок после `after`, разовый — выключается."""
    a.snooze_count = 0
    a.session_started_at = None
    if a.days_mask:
        a.next_fire_at = next_occurrence(a.hour, a.minute, a.days_mask, after, zone(user.timezone))
    else:
        a.enabled = False
        a.next_fire_at = None
    a.updated_at = now


@dataclass
class MorningResult:
    entry: LedgerEntry
    alarm: Alarm | None
    replayed: bool


async def morning(
    session: AsyncSession,
    user: User,
    alarm_id: str,
    *,
    action: str,
    occurred_at: datetime,
    idempotency_key: str,
    qr: str | None,
    now: datetime,
    skew: timedelta,
) -> MorningResult:
    """Утреннее действие с телефона. Повтор с тем же idempotency_key возвращает ту же запись."""
    user = await ledger.lock_user(session, user.id)
    existing = await ledger.find_by_key(session, user.id, idempotency_key)
    if existing is not None:
        if existing.alarm_id != alarm_id or existing.action != action:
            raise ApiError(409, "idempotency_conflict", "Этот ключ уже использован для другого действия")
        return MorningResult(existing, await session.get(Alarm, alarm_id), replayed=True)

    a = await get_alarm(session, user, alarm_id)
    if occurred_at > now + skew:
        raise ApiError(422, "time_in_future", "Время события из будущего — проверь часы телефона")
    fire = a.next_fire_at
    if not a.enabled or fire is None or occurred_at < fire - skew:
        raise ApiError(409, "alarm_not_ringing", "Этот будильник сейчас не звонит")
    if action == "missed":
        if occurred_at < fire + MISSED_AFTER - skew:
            raise ApiError(409, "too_early_for_missed", "Ещё не прошло 30 минут со звонка")
    elif occurred_at >= fire + MISSED_AFTER + skew:
        raise ApiError(409, "morning_expired", "Прошло больше 30 минут: подъём уже считается неподтверждённым")
    if action == "woke" and (not qr or qr.strip() != user.qr_secret):
        raise ApiError(422, "wrong_qr", "Это не твой QR-код")

    tariff = effective_tariff(user, occurred_at)
    snooze_price, dismiss_price = prices(tariff)
    price = {"woke": 0, "snoozed": snooze_price, "dismissed": dismiss_price, "missed": dismiss_price}[action]
    if action in ("snoozed", "dismissed"):
        bal = await ledger.balance(session, user.id)
        if bal < price:
            raise ApiError(
                402, "insufficient_funds", f"Не хватает {(price - bal) / 100:.0f} ₽. Остаётся только встать."
            )

    try:
        async with session.begin_nested():
            entry = await ledger.append(
                session,
                user,
                kind="morning",
                action=action,
                delta=-price,
                idempotency_key=idempotency_key,
                occurred_at=occurred_at,
                now=now,
                alarm_id=a.id,
                fire_at=fire,
                tariff=tariff,
            )
    except IntegrityError as e:
        raise ApiError(409, "morning_already_closed", "Это утро уже засчитано") from e

    if action == "snoozed":
        a.session_started_at = a.session_started_at or fire
        a.snooze_count += 1
        a.next_fire_at = occurred_at + SNOOZE
        a.updated_at = now
    else:
        _close_morning(a, user, occurred_at, now)
    await session.flush()
    return MorningResult(entry, a, replayed=False)


async def charge_missed_for_alarm(session: AsyncSession, alarm_id: str, *, now: datetime, grace: timedelta) -> int:
    """Телефон молчит дольше 30 минут + grace: списать «не подтвердил» за каждый просроченный звонок.
    Ключ детерминированный — повторный запуск задачи ничего не спишет дважды."""
    a = await session.get(Alarm, alarm_id)
    if a is None:
        return 0
    user = await ledger.lock_user(session, a.user_id)
    await session.refresh(a)
    charged = 0
    while a.enabled and a.next_fire_at is not None and a.next_fire_at + MISSED_AFTER + grace <= now:
        fire = a.next_fire_at
        at = fire + MISSED_AFTER
        tariff = effective_tariff(user, at)
        await ledger.append(
            session,
            user,
            kind="morning",
            action="missed",
            delta=-prices(tariff)[1],
            idempotency_key=f"missed:{a.id}:{int(fire.timestamp())}",
            occurred_at=at,
            now=now,
            alarm_id=a.id,
            fire_at=fire,
            tariff=tariff,
            source="server",
        )
        _close_morning(a, user, at, now)
        charged += 1
    await session.flush()
    return charged
