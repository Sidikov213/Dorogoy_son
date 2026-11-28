"""Фонды и перечисления. Деньги фонду уходят обычной банковской платёжкой с расчётного счёта —
здесь только учёт: кому, за какой месяц, сколько и каким платёжным поручением."""

import re
from dataclasses import dataclass
from datetime import date, datetime
from zoneinfo import ZoneInfo

from sqlalchemy.ext.asyncio import AsyncSession

from ..models import Fund, FundPayout
from .reports import local_period

MAX_PAYOUT_KOP = 100_000_000_00  # 100 млн ₽ — защита от лишних нулей


class FormError(Exception):
    """Ошибки полей формы: {поле: сообщение}."""

    def __init__(self, errors: dict[str, str]) -> None:
        super().__init__(", ".join(errors))
        self.errors = errors


def valid_inn(inn: str) -> bool:
    """ИНН: 10 цифр у организации (фонды — организации), 12 у ИП. Контрольные цифры ловят опечатки."""
    if not inn.isdigit() or len(inn) not in (10, 12):
        return False
    d = [int(c) for c in inn]

    def check(coeffs: list[int]) -> int:
        return sum(c * x for c, x in zip(coeffs, d, strict=False)) % 11 % 10

    if len(d) == 10:
        return check([2, 4, 10, 3, 5, 9, 4, 6, 8]) == d[9]
    return check([7, 2, 4, 10, 3, 5, 9, 4, 6, 8]) == d[10] and check([3, 7, 2, 4, 10, 3, 5, 9, 4, 6, 8]) == d[11]


_RUB = re.compile(r"^(\d+)(?:[.,](\d{1,2}))?$")


def parse_rub(text: str) -> int | None:
    """«29 750,50», «29750.5», «1 000 ₽» → копейки. Не число — None."""
    s = re.sub(r"[\s  ₽]|руб\.?", "", text or "", flags=re.IGNORECASE)
    m = _RUB.match(s)
    if not m:
        return None
    return int(m.group(1)) * 100 + int((m.group(2) or "0").ljust(2, "0"))


@dataclass
class FundIn:
    name: str
    inn: str
    url: str
    details: str
    note: str
    active: bool = True

    def clean(self) -> "FundIn":
        errors = {}
        name = self.name.strip()
        if not 2 <= len(name) <= 200:
            errors["name"] = "Название — от 2 до 200 символов"
        inn = re.sub(r"\s", "", self.inn)
        if inn and not valid_inn(inn):
            errors["inn"] = "ИНН не сходится: проверь цифры (у фонда их 10)"
        url = self.url.strip()
        if url and not re.match(r"^https?://[^\s]+\.[^\s]+$", url):
            errors["url"] = "Ссылка вида https://…"
        if len(url) > 300:
            errors["url"] = "Слишком длинная ссылка"
        if errors:
            raise FormError(errors)
        return FundIn(name, inn, url, self.details.strip()[:4000], self.note.strip()[:4000], self.active)


async def create_fund(session: AsyncSession, data: FundIn, now: datetime) -> Fund:
    d = data.clean()
    f = Fund(
        name=d.name,
        inn=d.inn or None,
        url=d.url,
        details=d.details,
        note=d.note,
        active=d.active,
        created_at=now,
        updated_at=now,
    )
    session.add(f)
    await session.flush()
    return f


async def update_fund(session: AsyncSession, f: Fund, data: FundIn, now: datetime) -> Fund:
    d = data.clean()
    f.name, f.inn, f.url, f.details, f.note, f.active = d.name, d.inn or None, d.url, d.details, d.note, d.active
    f.updated_at = now
    await session.flush()
    return f


@dataclass
class PayoutIn:
    fund_id: str
    period: str  # «2026-11»
    amount: str  # рубли, как ввели
    paid_on: str  # «2026-12-03»
    reference: str
    note: str


async def record_payout(session: AsyncSession, data: PayoutIn, tz: ZoneInfo, now: datetime) -> FundPayout:
    errors = {}
    fund = await session.get(Fund, data.fund_id) if data.fund_id else None
    if fund is None:
        errors["fund_id"] = "Выбери фонд"
    period = None
    m = re.match(r"^(\d{4})-(\d{2})$", data.period or "")
    if m and 1 <= int(m.group(2)) <= 12:
        period = (int(m.group(1)), int(m.group(2)))
        if period > local_period(now, tz) or period < (2020, 1):
            errors["period"] = "Месяц из будущего"
    else:
        errors["period"] = "Выбери месяц"
    amount = parse_rub(data.amount)
    if amount is None or amount <= 0:
        errors["amount"] = "Сумма в рублях, например 29 750,50"
    elif amount > MAX_PAYOUT_KOP:
        errors["amount"] = "Слишком большая сумма — проверь нули"
    paid_on = None
    try:
        paid_on = date.fromisoformat(data.paid_on)
    except (TypeError, ValueError):
        errors["paid_on"] = "Дата платёжки"
    else:
        if paid_on > now.astimezone(tz).date():
            errors["paid_on"] = "Дата из будущего"
        elif paid_on.year < 2020:
            errors["paid_on"] = "Проверь год"
    reference = data.reference.strip()
    if len(reference) > 64:
        errors["reference"] = "Не длиннее 64 символов"
    if errors:
        raise FormError(errors)
    p = FundPayout(
        fund_id=fund.id,
        year=period[0],
        month=period[1],
        amount=amount,
        paid_on=paid_on,
        reference=reference,
        note=data.note.strip()[:500],
        created_at=now,
    )
    session.add(p)
    await session.flush()
    return p


async def cancel_payout(session: AsyncSession, payout_id: str, now: datetime) -> FundPayout | None:
    p = await session.get(FundPayout, payout_id)
    if p is None:
        return None
    if p.cancelled_at is None:
        p.cancelled_at = now
        await session.flush()
    return p
