from typing import Annotated

from fastapi import APIRouter, Header, Query, Request
from sqlalchemy import select

from ..domain import payments as pay
from ..domain.summary import month_summary
from ..errors import ApiError
from ..models import LedgerEntry, Payment
from ..schemas import LedgerOut, MockWebhookIn, PaymentIn, PaymentOut, SummaryOut
from .deps import NowDep, SessionDep, SettingsDep, UserDep
from .views import ledger_out, payment_out

router = APIRouter(tags=["money"])


@router.get("/ledger", response_model=list[LedgerOut])
async def get_ledger(
    user: UserDep,
    session: SessionDep,
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
    before_no: Annotated[int | None, Query(ge=1)] = None,
):
    """История: новые сверху, листать по before_no."""
    q = select(LedgerEntry).where(LedgerEntry.user_id == user.id)
    if before_no is not None:
        q = q.where(LedgerEntry.no < before_no)
    rows = (await session.execute(q.order_by(LedgerEntry.no.desc()).limit(limit))).scalars()
    return [ledger_out(e) for e in rows]


@router.get("/summary", response_model=SummaryOut)
async def get_summary(
    user: UserDep,
    session: SessionDep,
    year: Annotated[int, Query(ge=2020, le=2100)],
    month: Annotated[int, Query(ge=1, le=12)],
):
    s = await month_summary(session, user, year, month)
    return SummaryOut(
        year=s.year,
        month=s.month,
        marks=s.marks,
        counts=s.counts,
        paid_kop=s.paid,
        shelter_kop=s.shelter,
        service_kop=s.service,
        store_kop=s.store,
        clean_streak=s.clean_streak,
    )


@router.post("/payments", response_model=PaymentOut, status_code=201)
async def create_payment(body: PaymentIn, user: UserDep, session: SessionDep, now: NowDep):
    """Начать пополнение. Баланс вырастет только после подтверждения платёжки."""
    p = await pay.create_payment(session, user, amount=body.amount_kop, idempotency_key=body.idempotency_key, now=now)
    await session.commit()
    return payment_out(p)


@router.get("/payments/{payment_id}", response_model=PaymentOut)
async def get_payment(payment_id: str, user: UserDep, session: SessionDep):
    p = await session.get(Payment, payment_id)
    if p is None or p.user_id != user.id:
        raise ApiError(404, "payment_not_found", "Платёж не найден")
    return payment_out(p)


@router.post("/payments/{payment_id}/dev-confirm", response_model=PaymentOut)
async def dev_confirm_payment(payment_id: str, user: UserDep, session: SessionDep, settings: SettingsDep, now: NowDep):
    """Только в разработке: изобразить успешную оплату (то же, что сделает вебхук платёжки)."""
    if not settings.is_dev:
        raise ApiError(404, "not_found", "Not Found")
    p = await session.get(Payment, payment_id)
    if p is None or p.user_id != user.id:
        raise ApiError(404, "payment_not_found", "Платёж не найден")
    p = await pay.apply_provider_status(session, payment_id, "succeeded", now)
    await session.commit()
    return payment_out(p)


@router.post("/webhooks/payments/mock", status_code=200)
async def mock_payment_webhook(
    request: Request,
    session: SessionDep,
    settings: SettingsDep,
    now: NowDep,
    x_signature: Annotated[str | None, Header()] = None,
):
    """Уведомление платёжки. Подпись: hex(HMAC-SHA256(секрет, тело)) в заголовке X-Signature.
    Настоящая ЮKassa/RuStore заменит этот обработчик своим форматом и проверкой."""
    raw = await request.body()
    if not pay.verify_signature(settings.payments_webhook_secret, raw, x_signature):
        raise ApiError(401, "bad_signature", "Подпись уведомления не сошлась")
    body = MockWebhookIn.model_validate_json(raw)
    p = await pay.apply_provider_status(session, body.payment_id, body.status, now)
    await session.commit()
    return {"ok": True, "status": p.status}
