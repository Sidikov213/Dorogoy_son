"""Пополнение. Сейчас — заглушка платёжки (provider=mock); вместо неё встанет ЮKassa или RuStore.
Главное правило уже настоящее: деньги на счёт зачисляет только подтверждённое уведомление платёжки
(вебхук с подписью), а не приложение."""

import hashlib
import hmac
from datetime import datetime

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..errors import ApiError
from ..models import Payment, User
from . import ledger
from .rules import MAX_TOPUP_KOP, MIN_TOPUP_KOP


async def create_payment(session: AsyncSession, user: User, *, amount: int, idempotency_key: str, now: datetime) -> Payment:
    if not MIN_TOPUP_KOP <= amount <= MAX_TOPUP_KOP:
        raise ApiError(422, "bad_amount", f"Пополнение — от {MIN_TOPUP_KOP // 100} до {MAX_TOPUP_KOP // 100} ₽")
    q = select(Payment).where(Payment.user_id == user.id, Payment.idempotency_key == idempotency_key)
    existing = (await session.execute(q)).scalar_one_or_none()
    if existing is not None:
        return existing
    p = Payment(user_id=user.id, amount=amount, idempotency_key=idempotency_key, created_at=now)
    session.add(p)
    await session.flush()
    p.provider_payment_id = f"mock_{p.id}"
    return p


def sign(secret: str, body: bytes) -> str:
    return hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()


def verify_signature(secret: str, body: bytes, signature: str | None) -> bool:
    return bool(signature) and hmac.compare_digest(sign(secret, body), signature)


async def apply_provider_status(session: AsyncSession, payment_id: str, status: str, now: datetime) -> Payment:
    """Статус от платёжки. Повторное уведомление ничего не зачисляет второй раз."""
    p = await session.get(Payment, payment_id)
    if p is None:
        raise ApiError(404, "payment_not_found", "Платёж не найден")
    user = await ledger.lock_user(session, p.user_id)
    await session.refresh(p)
    if p.status != "pending":
        return p
    if status == "succeeded":
        p.status = "succeeded"
        p.confirmed_at = now
        await ledger.append(
            session,
            user,
            kind="topup",
            delta=p.amount,
            idempotency_key=f"payment:{p.id}",
            occurred_at=now,
            now=now,
            payment_id=p.id,
            source="payment",
        )
    elif status == "canceled":
        p.status = "canceled"
    else:
        raise ApiError(422, "bad_status", "Неизвестный статус платежа")
    await session.flush()
    return p
