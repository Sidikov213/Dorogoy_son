"""Аккаунт: QR-онбординг, смена кода, тариф, часовой пояс."""

import secrets
from datetime import datetime

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..errors import ApiError
from ..models import Alarm, User
from .rules import TARIFFS, is_cheaper, next_monday, next_occurrence, zone

_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def new_qr_secret() -> str:
    return "DOROGOYSON:1:" + "".join(secrets.choice(_ALPHABET) for _ in range(20))


async def upsert_telegram_user(
    session: AsyncSession, *, telegram_id: int, name: str, username: str | None, now: datetime
) -> User:
    user = (await session.execute(select(User).where(User.telegram_id == telegram_id))).scalar_one_or_none()
    if user is None:
        user = User(telegram_id=telegram_id, name=name, username=username, created_at=now, qr_secret=new_qr_secret())
        session.add(user)
    else:
        user.name = name or user.name
        user.username = username
    await session.flush()
    return user


def finish_onboarding(user: User, raw: str, now: datetime) -> None:
    """Вход в приложение — только после скана распечатанного кода."""
    if raw.strip() != user.qr_secret:
        raise ApiError(422, "wrong_qr", "Это не твой код. Отсканируй распечатку из приложения.")
    user.onboarded_at = user.onboarded_at or now


def start_qr_regeneration(user: User) -> str:
    """Новый код печатается и сканируется с бумаги; до подтверждения работает старый."""
    if not user.pending_qr_secret:
        user.pending_qr_secret = new_qr_secret()
    return user.pending_qr_secret


def confirm_qr_regeneration(user: User, raw: str) -> None:
    if not user.pending_qr_secret or raw.strip() != user.pending_qr_secret:
        raise ApiError(422, "wrong_qr", "Это не новый код. Отсканируй свежую распечатку.")
    user.qr_secret = user.pending_qr_secret
    user.pending_qr_secret = None


def cancel_qr_regeneration(user: User) -> None:
    user.pending_qr_secret = None


def apply_pending_tariff(user: User, now: datetime) -> bool:
    if user.pending_tariff and user.pending_tariff_from and now >= user.pending_tariff_from:
        user.tariff = user.pending_tariff
        user.pending_tariff = None
        user.pending_tariff_from = None
        return True
    return False


def set_tariff(user: User, tariff: str, now: datetime) -> None:
    """Дороже — сразу. Дешевле — только с ближайшего понедельника, чтобы не сбавить цену вечером перед сном."""
    if tariff not in TARIFFS:
        raise ApiError(422, "unknown_tariff", "Нет такого тарифа")
    apply_pending_tariff(user, now)
    if tariff == user.tariff:
        user.pending_tariff = None
        user.pending_tariff_from = None
    elif is_cheaper(tariff, user.tariff):
        user.pending_tariff = tariff
        user.pending_tariff_from = next_monday(now, zone(user.timezone))
    else:
        user.tariff = tariff
        user.pending_tariff = None
        user.pending_tariff_from = None


async def set_timezone(session: AsyncSession, user: User, tz_name: str, now: datetime) -> None:
    """Смена пояса пересчитывает звонки, которые ещё не начались."""
    try:
        tz = zone(tz_name)
    except ValueError as e:
        raise ApiError(422, "unknown_timezone", "Неизвестный часовой пояс") from e
    user.timezone = tz_name
    alarms = (await session.execute(select(Alarm).where(Alarm.user_id == user.id))).scalars()
    for a in alarms:
        if a.enabled and a.session_started_at is None and a.next_fire_at and a.next_fire_at > now:
            a.next_fire_at = next_occurrence(a.hour, a.minute, a.days_mask, now, tz)
            a.updated_at = now
