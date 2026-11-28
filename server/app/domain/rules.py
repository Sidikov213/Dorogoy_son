"""Правила продукта: те же, что в приложении (lib/model/*.dart), но деньги — в копейках."""

from dataclasses import dataclass
from datetime import UTC, date, datetime, timedelta
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

# Тариф: (отложить, выключить), копейки.
TARIFFS: dict[str, tuple[int, int]] = {
    "soft": (3_000, 5_000),
    "serious": (9_000, 19_900),
    "hard": (30_000, 50_000),
}
TARIFF_ORDER = ["soft", "serious", "hard"]
TARIFF_TITLES = {"soft": "Мягкий", "serious": "Серьёзный", "hard": "Жёсткий"}

SNOOZE = timedelta(minutes=10)
MISSED_AFTER = timedelta(minutes=30)
STEPS_REQUIRED = 20

STORE_RATE = 0.15
SHELTER_RATE = 0.70

MIN_TOPUP_KOP = 100_00
MAX_TOPUP_KOP = 50_000_00

ACTIONS = ("woke", "snoozed", "dismissed", "missed")


def prices(tariff: str) -> tuple[int, int]:
    return TARIFFS[tariff]


def is_cheaper(a: str, b: str) -> bool:
    return TARIFF_ORDER.index(a) < TARIFF_ORDER.index(b)


@dataclass(frozen=True)
class Split:
    store: int
    shelter: int
    service: int


def split(amount: int) -> Split:
    """Куда уходит штраф: 15% комиссия магазина, из остатка 70% приюту, 30% сервису. Части в сумме = amount."""
    if amount <= 0:
        return Split(0, 0, 0)
    store = round(amount * STORE_RATE)
    net = amount - store
    shelter = round(net * SHELTER_RATE)
    return Split(store, shelter, net - shelter)


def zone(name: str) -> ZoneInfo:
    try:
        return ZoneInfo(name)
    except (ZoneInfoNotFoundError, ValueError) as e:
        raise ValueError(f"unknown timezone {name!r}") from e


def days_to_mask(days: list[int] | set[int]) -> int:
    m = 0
    for d in days:
        if not 1 <= d <= 7:
            raise ValueError("day must be 1..7")
        m |= 1 << (d - 1)
    return m


def mask_to_days(mask: int) -> list[int]:
    return [d for d in range(1, 8) if mask & (1 << (d - 1))]


def next_occurrence(hour: int, minute: int, mask: int, after: datetime, tz: ZoneInfo) -> datetime:
    """Первый звонок строго после `after` по местному времени пользователя. Возвращает UTC."""
    local = after.astimezone(tz)
    for i in range(0, 9):
        d: date = local.date() + timedelta(days=i)
        cand = datetime(d.year, d.month, d.day, hour, minute, tzinfo=tz)
        if cand <= local:
            continue
        if mask == 0 or mask & (1 << (cand.isoweekday() - 1)):
            return cand.astimezone(UTC)
    raise AssertionError("unreachable: mask has a day within a week")


def next_monday(after: datetime, tz: ZoneInfo) -> datetime:
    """Начало ближайшего понедельника после `after` по местному времени. UTC."""
    local = after.astimezone(tz)
    d = local.date() + timedelta(days=8 - local.isoweekday())
    return datetime(d.year, d.month, d.day, tzinfo=tz).astimezone(UTC)
