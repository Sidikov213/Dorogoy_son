"""Тела запросов и ответов. Деньги — в копейках (поля *_kop), время — ISO 8601 с поясом."""

from datetime import datetime
from typing import Literal

from pydantic import AwareDatetime, BaseModel, Field, field_validator

TariffName = Literal["soft", "serious", "hard"]
Action = Literal["woke", "snoozed", "dismissed", "missed"]


class UserOut(BaseModel):
    id: str
    name: str
    username: str | None


class TokenOut(BaseModel):
    token: str
    expires_at: datetime
    user: UserOut


class TelegramLoginIn(BaseModel):
    id: int
    first_name: str
    last_name: str | None = None
    username: str | None = None
    photo_url: str | None = None
    auth_date: int
    hash: str


class DevLoginIn(BaseModel):
    telegram_id: int
    name: str = "Тестовый"
    username: str | None = None


class PricesOut(BaseModel):
    snooze_kop: int
    dismiss_kop: int


class MeOut(BaseModel):
    id: str
    name: str
    username: str | None
    timezone: str
    tariff: TariffName
    prices: PricesOut
    pending_tariff: TariffName | None
    pending_tariff_from: datetime | None
    onboarded: bool
    balance_kop: int
    has_topped_up: bool
    alarms_blocked_reason: str | None


class MePatch(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=128)
    timezone: str | None = None


class TariffIn(BaseModel):
    tariff: TariffName


class QrOut(BaseModel):
    qr: str
    onboarded: bool
    pending_qr: str | None


class QrScanIn(BaseModel):
    raw: str = Field(min_length=1, max_length=256)


def _days(v: list[int]) -> list[int]:
    if any(not 1 <= d <= 7 for d in v):
        raise ValueError("дни — числа 1..7 (пн..вс)")
    return sorted(set(v))


class AlarmIn(BaseModel):
    hour: int = Field(ge=0, le=23)
    minute: int = Field(ge=0, le=59)
    days: list[int] = Field(default_factory=list, max_length=7)
    label: str = Field(default="", max_length=40)

    _v = field_validator("days")(_days)


class AlarmPatch(BaseModel):
    hour: int | None = Field(default=None, ge=0, le=23)
    minute: int | None = Field(default=None, ge=0, le=59)
    days: list[int] | None = Field(default=None, max_length=7)
    label: str | None = Field(default=None, max_length=40)
    enabled: bool | None = None

    @field_validator("days")
    @classmethod
    def _check_days(cls, v):
        return None if v is None else _days(v)


class AlarmOut(BaseModel):
    id: str
    hour: int
    minute: int
    days: list[int]
    label: str
    enabled: bool
    next_fire_at: datetime | None
    snooze_count: int
    in_session: bool
    ringing: bool
    locked_reason: str | None


class MorningIn(BaseModel):
    action: Action
    occurred_at: AwareDatetime
    idempotency_key: str = Field(min_length=8, max_length=64)
    qr: str | None = Field(default=None, max_length=256)


class SplitOut(BaseModel):
    store_kop: int
    shelter_kop: int
    service_kop: int


class LedgerOut(BaseModel):
    id: str
    no: int
    kind: Literal["topup", "morning"]
    action: Action | None
    amount_kop: int
    delta_kop: int
    alarm_id: str | None
    tariff: TariffName | None
    split: SplitOut | None
    source: str
    occurred_at: datetime


class MorningOut(BaseModel):
    entry: LedgerOut
    alarm: AlarmOut | None
    balance_kop: int
    replayed: bool


class SummaryOut(BaseModel):
    year: int
    month: int
    marks: dict[int, Literal["clean", "snoozed", "gave_up"]]
    counts: dict[str, int]
    paid_kop: int
    shelter_kop: int
    service_kop: int
    store_kop: int
    clean_streak: int


class PaymentIn(BaseModel):
    amount_kop: int = Field(gt=0)
    idempotency_key: str = Field(min_length=8, max_length=64)


class PaymentOut(BaseModel):
    id: str
    amount_kop: int
    status: Literal["pending", "succeeded", "canceled"]
    provider: str
    confirmation_url: str | None
    created_at: datetime
    confirmed_at: datetime | None


class MockWebhookIn(BaseModel):
    payment_id: str
    status: Literal["succeeded", "canceled"]
