"""Отчёты для админки: деньги по месяцам и долг перед фондами.

Правила учёта:
- Месяц записи — по времени, когда её принял сервер (created_at), в поясе DS_REPORT_TIMEZONE.
  Закрытый месяц задним числом не меняется, даже если телефон без сети прислал утро позже.
- Фонду идёт доля только от оплаченных штрафов. «Не подтвердил» может увести баланс в минус:
  такой штраф начислен, но денег за ним нет. Оплаченным он станет, когда человек пополнит счёт,
  и попадёт в месяц пополнения. У каждого пользователя в любой момент
  оплачено = min(все штрафы, все пополнения); прирост считаем по порядку записей.
- Разбивка (15% магазину, из остатка 70% приюту, 30% сервису) — от суммы оплаченных за месяц.

Всё считается в памяти по всему журналу: для прототипа достаточно, на тысячах пользователей
это станет агрегатом в SQL.
"""

from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from ..models import Alarm, Fund, FundPayout, LedgerEntry, Payment, User
from .rules import ACTIONS, split

Period = tuple[int, int]  # (год, месяц)


@dataclass
class MonthRow:
    year: int
    month: int
    topups: int = 0  # пополнения, копейки
    fines: int = 0  # штрафы начислены
    paid: int = 0  # из них оплачены деньгами со счёта (в том числе погашенные долги прошлых месяцев)
    paid_out: int = 0  # перечислено фондам за этот месяц (без отменённых записей)

    @property
    def period(self) -> Period:
        return (self.year, self.month)

    @property
    def store(self) -> int:
        return split(self.paid).store

    @property
    def shelter(self) -> int:
        return split(self.paid).shelter

    @property
    def service(self) -> int:
        return split(self.paid).service

    @property
    def remaining(self) -> int:
        """Сколько ещё перечислить фондам за месяц. Меньше нуля — перечислили больше."""
        return self.shelter - self.paid_out


@dataclass
class FundsReport:
    months: list[MonthRow]  # новые сверху: текущий, прошлый и все месяцы с движением денег
    shelter_total: int = 0
    paid_out_total: int = 0
    current: Period = (0, 0)

    @property
    def outstanding(self) -> int:
        return self.shelter_total - self.paid_out_total

    @property
    def due(self) -> int:
        """Сколько пора перечислить сейчас: долг за закрытые месяцы, без текущего."""
        return sum(m.remaining for m in self.months if m.period != self.current and m.remaining > 0)

    def row(self, period: Period) -> MonthRow | None:
        return next((m for m in self.months if m.period == period), None)


def local_period(at: datetime, tz: ZoneInfo) -> Period:
    local = at.astimezone(tz)
    return (local.year, local.month)


def recent_periods(now: datetime, tz: ZoneInfo, n: int = 12) -> list[Period]:
    y, m = local_period(now, tz)
    out = []
    for _ in range(n):
        out.append((y, m))
        y, m = (y, m - 1) if m > 1 else (y - 1, 12)
    return out


async def funds_report(session: AsyncSession, tz: ZoneInfo, now: datetime) -> FundsReport:
    # Текущий и прошлый месяц — всегда (прошлый перечисляют в начале текущего), остальные — если были деньги.
    rows: dict[Period, MonthRow] = {p: MonthRow(*p) for p in recent_periods(now, tz, 2)}

    def row(p: Period) -> MonthRow:
        if p not in rows:
            rows[p] = MonthRow(*p)
        return rows[p]

    q = select(LedgerEntry.user_id, LedgerEntry.kind, LedgerEntry.delta, LedgerEntry.created_at).order_by(
        LedgerEntry.user_id, LedgerEntry.no
    )
    user, fines, topups, covered = None, 0, 0, 0
    for user_id, kind, delta, created_at in await session.execute(q):
        if user_id != user:
            user, fines, topups, covered = user_id, 0, 0, 0
        r = row(local_period(created_at, tz))
        if kind == "topup":
            topups += delta
            r.topups += delta
        elif delta < 0:
            fines += -delta
            r.fines += -delta
        now_covered = min(fines, topups)
        r.paid += now_covered - covered
        covered = now_covered

    q = select(FundPayout.year, FundPayout.month, func.sum(FundPayout.amount)).where(FundPayout.cancelled_at.is_(None))
    for y, m, total in await session.execute(q.group_by(FundPayout.year, FundPayout.month)):
        row((y, m)).paid_out += int(total)

    months = sorted(rows.values(), key=lambda r: r.period, reverse=True)
    return FundsReport(
        months=months,
        shelter_total=sum(m.shelter for m in months),
        paid_out_total=sum(m.paid_out for m in months),
        current=local_period(now, tz),
    )


async def balances(session: AsyncSession) -> dict[str, int]:
    q = select(LedgerEntry.user_id, func.sum(LedgerEntry.delta)).group_by(LedgerEntry.user_id)
    return {uid: int(total) for uid, total in await session.execute(q)}


@dataclass
class Overview:
    users_total: int
    users_onboarded: int
    users_new_7d: int
    alarms_enabled: int
    on_accounts: int  # сумма положительных балансов
    debts: int  # сумма долгов (отрицательных балансов), положительным числом
    debtors: int
    mornings_30d: dict[str, int] = field(default_factory=dict)
    recent: list[tuple[LedgerEntry, User]] = field(default_factory=list)

    @property
    def mornings_total(self) -> int:
        return sum(self.mornings_30d.values())

    @property
    def woke_share(self) -> int | None:
        """Доля утр за 30 дней, когда встали бесплатно, в процентах."""
        total = self.mornings_total
        return round(100 * self.mornings_30d.get("woke", 0) / total) if total else None


async def overview(session: AsyncSession, now: datetime) -> Overview:
    users_total = (await session.execute(select(func.count(User.id)))).scalar_one()
    onboarded = (await session.execute(select(func.count(User.id)).where(User.onboarded_at.is_not(None)))).scalar_one()
    new_7d = (
        await session.execute(select(func.count(User.id)).where(User.created_at >= now - timedelta(days=7)))
    ).scalar_one()
    alarms_on = (await session.execute(select(func.count(Alarm.id)).where(Alarm.enabled.is_(True)))).scalar_one()
    bal = await balances(session)
    q = (
        select(LedgerEntry.action, func.count(LedgerEntry.id))
        .where(LedgerEntry.kind == "morning", LedgerEntry.occurred_at >= now - timedelta(days=30))
        .group_by(LedgerEntry.action)
    )
    mornings = {a: 0 for a in ACTIONS} | {a: int(n) for a, n in await session.execute(q)}
    q = select(LedgerEntry, User).join(User, User.id == LedgerEntry.user_id)
    recent = [(e, u) for e, u in await session.execute(q.order_by(LedgerEntry.created_at.desc()).limit(12))]
    return Overview(
        users_total=users_total,
        users_onboarded=onboarded,
        users_new_7d=new_7d,
        alarms_enabled=alarms_on,
        on_accounts=sum(b for b in bal.values() if b > 0),
        debts=-sum(b for b in bal.values() if b < 0),
        debtors=sum(1 for b in bal.values() if b < 0),
        mornings_30d=mornings,
        recent=recent,
    )


@dataclass
class UserRow:
    user: User
    balance: int
    alarms_enabled: int


async def find_users(session: AsyncSession, query: str | None, limit: int = 100) -> list[UserRow]:
    """Поиск по имени, @username или Telegram ID. Новые сверху."""
    q = select(User)
    text = (query or "").strip().lstrip("@")
    if text:
        like = f"%{text}%"
        cond = User.name.ilike(like) | User.username.ilike(like)
        if text.isdigit():
            cond = cond | (User.telegram_id == int(text))
        q = q.where(cond)
    users = list((await session.execute(q.order_by(User.created_at.desc()).limit(limit))).scalars())
    if not users:
        return []
    ids = [u.id for u in users]
    bal = dict(
        (uid, int(t))
        for uid, t in await session.execute(
            select(LedgerEntry.user_id, func.sum(LedgerEntry.delta))
            .where(LedgerEntry.user_id.in_(ids))
            .group_by(LedgerEntry.user_id)
        )
    )
    alarms = dict(
        (uid, int(n))
        for uid, n in await session.execute(
            select(Alarm.user_id, func.count(Alarm.id))
            .where(Alarm.user_id.in_(ids), Alarm.enabled.is_(True))
            .group_by(Alarm.user_id)
        )
    )
    return [UserRow(u, bal.get(u.id, 0), alarms.get(u.id, 0)) for u in users]


@dataclass
class UserCard:
    user: User
    balance: int
    topped_up: int
    fined: int
    alarms: list[Alarm]
    ledger: list[LedgerEntry]
    payments: list[Payment]


async def user_card(session: AsyncSession, user: User) -> UserCard:
    entries = list(
        (
            await session.execute(
                select(LedgerEntry).where(LedgerEntry.user_id == user.id).order_by(LedgerEntry.no.desc())
            )
        ).scalars()
    )
    alarms = list(
        (await session.execute(select(Alarm).where(Alarm.user_id == user.id).order_by(Alarm.hour, Alarm.minute)))
        .scalars()
    )
    payments = list(
        (
            await session.execute(
                select(Payment).where(Payment.user_id == user.id).order_by(Payment.created_at.desc()).limit(50)
            )
        ).scalars()
    )
    return UserCard(
        user=user,
        balance=sum(e.delta for e in entries),
        topped_up=sum(e.delta for e in entries if e.kind == "topup"),
        fined=-sum(e.delta for e in entries if e.kind == "morning"),
        alarms=alarms,
        ledger=entries[:100],
        payments=payments,
    )


async def payments_page(session: AsyncSession, status: str | None, limit: int = 100) -> list[tuple[Payment, User]]:
    q = select(Payment, User).join(User, User.id == Payment.user_id)
    if status:
        q = q.where(Payment.status == status)
    return [(p, u) for p, u in await session.execute(q.order_by(Payment.created_at.desc()).limit(limit))]


async def funds_with_totals(session: AsyncSession) -> list[tuple[Fund, int]]:
    """Фонды (сначала действующие) и сколько каждому перечислено за всё время."""
    q = (
        select(Fund, func.coalesce(func.sum(FundPayout.amount), 0))
        .outerjoin(FundPayout, (FundPayout.fund_id == Fund.id) & FundPayout.cancelled_at.is_(None))
        .group_by(Fund.id)
        .order_by(Fund.active.desc(), Fund.name)
    )
    return [(f, int(t)) for f, t in await session.execute(q)]


async def payouts(session: AsyncSession, limit: int = 100) -> list[tuple[FundPayout, Fund]]:
    q = select(FundPayout, Fund).join(Fund, Fund.id == FundPayout.fund_id)
    q = q.order_by(FundPayout.paid_on.desc(), FundPayout.created_at.desc()).limit(limit)
    return [(p, f) for p, f in await session.execute(q)]


def today_local(now: datetime, tz: ZoneInfo) -> date:
    return now.astimezone(tz).date()
