"""Таблицы. Деньги — в копейках, целыми числами. Время — UTC (timezone-aware)."""

import uuid
from datetime import UTC, date, datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    TypeDecorator,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column

from .db import Base


class UtcDateTime(TypeDecorator):
    """Всегда UTC с часовым поясом — и в Postgres, и в SQLite (который пояс теряет)."""

    impl = DateTime(timezone=True)
    cache_ok = True

    def process_bind_param(self, value, dialect):
        if value is None:
            return None
        if value.tzinfo is None:
            raise ValueError("naive datetime")
        value = value.astimezone(UTC)
        return value.replace(tzinfo=None) if dialect.name == "sqlite" else value

    def process_result_value(self, value, dialect):
        if value is None:
            return None
        return value.replace(tzinfo=UTC) if value.tzinfo is None else value.astimezone(UTC)


def new_id() -> str:
    return str(uuid.uuid4())


class User(Base):
    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    telegram_id: Mapped[int] = mapped_column(BigInteger, unique=True, index=True)
    name: Mapped[str] = mapped_column(String(128), default="")
    username: Mapped[str | None] = mapped_column(String(64), nullable=True)
    timezone: Mapped[str] = mapped_column(String(64), default="Europe/Moscow")
    tariff: Mapped[str] = mapped_column(String(16), default="soft")
    pending_tariff: Mapped[str | None] = mapped_column(String(16), nullable=True)
    pending_tariff_from: Mapped[datetime | None] = mapped_column(UtcDateTime(), nullable=True)
    # Личный QR: подъём засчитывается только по нему. Новый код ждёт скана распечатки.
    qr_secret: Mapped[str] = mapped_column(String(64), default="")
    pending_qr_secret: Mapped[str | None] = mapped_column(String(64), nullable=True)
    # Онбординг закончен, когда распечатанный код отсканирован.
    onboarded_at: Mapped[datetime | None] = mapped_column(UtcDateTime(), nullable=True)
    created_at: Mapped[datetime] = mapped_column(UtcDateTime())


class Alarm(Base):
    __tablename__ = "alarms"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    hour: Mapped[int] = mapped_column(Integer)
    minute: Mapped[int] = mapped_column(Integer)
    days_mask: Mapped[int] = mapped_column(Integer, default=0)  # бит 0 — пн … бит 6 — вс; 0 — один раз
    label: Mapped[str] = mapped_column(String(40), default="")
    enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    next_fire_at: Mapped[datetime | None] = mapped_column(UtcDateTime(), nullable=True, index=True)
    snooze_count: Mapped[int] = mapped_column(Integer, default=0)
    session_started_at: Mapped[datetime | None] = mapped_column(UtcDateTime(), nullable=True)
    created_at: Mapped[datetime] = mapped_column(UtcDateTime())
    updated_at: Mapped[datetime] = mapped_column(UtcDateTime())


class LedgerEntry(Base):
    """Неизменяемая запись о движении денег. Баланс = сумма delta."""

    __tablename__ = "ledger"
    __table_args__ = (
        UniqueConstraint("user_id", "idempotency_key", name="uq_ledger_idem"),
        UniqueConstraint("user_id", "no", name="uq_ledger_no"),
        Index("ix_ledger_user_at", "user_id", "occurred_at"),
        # Один звонок закрывается одной записью: двойного штрафа за одно утро не бывает.
        UniqueConstraint("alarm_id", "fire_at", name="uq_ledger_fire"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    no: Mapped[int] = mapped_column(Integer)  # номер чека, сквозной у пользователя
    kind: Mapped[str] = mapped_column(String(16))  # topup | morning
    action: Mapped[str | None] = mapped_column(String(16), nullable=True)  # woke | snoozed | dismissed | missed
    delta: Mapped[int] = mapped_column(BigInteger)  # копейки: + пополнение, − штраф
    alarm_id: Mapped[str | None] = mapped_column(String(36), nullable=True)
    fire_at: Mapped[datetime | None] = mapped_column(UtcDateTime(), nullable=True)  # какой звонок закрыт
    tariff: Mapped[str | None] = mapped_column(String(16), nullable=True)
    payment_id: Mapped[str | None] = mapped_column(String(36), nullable=True, unique=True)
    idempotency_key: Mapped[str] = mapped_column(String(64))
    source: Mapped[str] = mapped_column(String(16), default="client")  # client | server | payment
    occurred_at: Mapped[datetime] = mapped_column(UtcDateTime())
    created_at: Mapped[datetime] = mapped_column(UtcDateTime())


class Payment(Base):
    """Пополнение. Деньги на счёт зачисляет только подтверждение платёжки (вебхук), не приложение."""

    __tablename__ = "payments"
    __table_args__ = (UniqueConstraint("user_id", "idempotency_key", name="uq_payment_idem"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    amount: Mapped[int] = mapped_column(BigInteger)  # копейки
    status: Mapped[str] = mapped_column(String(16), default="pending")  # pending | succeeded | canceled
    provider: Mapped[str] = mapped_column(String(16), default="mock")
    provider_payment_id: Mapped[str | None] = mapped_column(String(64), nullable=True, unique=True)
    idempotency_key: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[datetime] = mapped_column(UtcDateTime())
    confirmed_at: Mapped[datetime | None] = mapped_column(UtcDateTime(), nullable=True)


class Fund(Base):
    """Приют или фонд, куда уходит доля штрафов. Заводится в админке после договора с фондом."""

    __tablename__ = "funds"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    name: Mapped[str] = mapped_column(String(200))
    inn: Mapped[str | None] = mapped_column(String(12), nullable=True)
    details: Mapped[str] = mapped_column(Text, default="")  # реквизиты для платёжки
    url: Mapped[str] = mapped_column(String(300), default="")
    note: Mapped[str] = mapped_column(Text, default="")  # договор, контакт, что обещали
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(UtcDateTime())
    updated_at: Mapped[datetime] = mapped_column(UtcDateTime())


class FundPayout(Base):
    """Перечисление фонду за месяц — запись о банковском платеже, который сделан вручную.
    Не удаляется: ошибочную запись отменяют (cancelled_at), история остаётся."""

    __tablename__ = "fund_payouts"
    __table_args__ = (Index("ix_fund_payouts_period", "year", "month"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    fund_id: Mapped[str] = mapped_column(ForeignKey("funds.id", ondelete="RESTRICT"), index=True)
    year: Mapped[int] = mapped_column(Integer)  # за какой месяц
    month: Mapped[int] = mapped_column(Integer)
    amount: Mapped[int] = mapped_column(BigInteger)  # копейки
    paid_on: Mapped[date] = mapped_column(Date)  # дата платёжки
    reference: Mapped[str] = mapped_column(String(64), default="")  # номер платёжного поручения
    note: Mapped[str] = mapped_column(String(500), default="")
    created_at: Mapped[datetime] = mapped_column(UtcDateTime())
    cancelled_at: Mapped[datetime | None] = mapped_column(UtcDateTime(), nullable=True)
