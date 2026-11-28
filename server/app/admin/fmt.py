"""Форматирование для шаблонов: рубли, даты, подписи."""

from datetime import date, datetime
from zoneinfo import ZoneInfo

from ..domain.rules import TARIFF_TITLES, mask_to_days

NBSP = " "
MONTHS = ["январь", "февраль", "март", "апрель", "май", "июнь", "июль", "август", "сентябрь", "октябрь", "ноябрь", "декабрь"]
MONTHS_SHORT = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
DAYS_SHORT = ["пн", "вт", "ср", "чт", "пт", "сб", "вс"]

ACTION_TITLES = {
    "woke": "Встал",
    "snoozed": "Отложил",
    "dismissed": "Выключил",
    "missed": "Не подтвердил",
}
PAYMENT_STATUS = {"pending": "Ждёт оплаты", "succeeded": "Оплачен", "canceled": "Отменён"}


def rub(kop: int | None, signed: bool = False) -> str:
    """12345678 → «123 456,78 ₽», 500000 → «5 000 ₽»."""
    if kop is None:
        return "—"
    sign = "−" if kop < 0 else ("+" if signed and kop > 0 else "")
    whole, frac = divmod(abs(kop), 100)
    s = f"{whole:,}".replace(",", NBSP)
    if frac:
        s += f",{frac:02d}"
    return f"{sign}{s}{NBSP}₽"


def rub_input(kop: int) -> str:
    """Для поля ввода: 297550 → «2975,50»."""
    whole, frac = divmod(max(kop, 0), 100)
    return f"{whole},{frac:02d}" if frac else str(whole)


def month_title(year: int, month: int) -> str:
    return f"{MONTHS[month - 1].capitalize()} {year}"


class Fmt:
    """Даты — в поясе отчётов (по умолчанию Москва)."""

    def __init__(self, tz: ZoneInfo, now: datetime) -> None:
        self.tz = tz
        self.now = now

    def dt(self, value: datetime | None) -> str:
        if value is None:
            return "—"
        local = value.astimezone(self.tz)
        year = "" if local.year == self.now.astimezone(self.tz).year else f" {local.year}"
        return f"{local.day}{NBSP}{MONTHS_SHORT[local.month - 1]}{year}, {local:%H:%M}"

    def day(self, value: date | None) -> str:
        if value is None:
            return "—"
        return f"{value.day}{NBSP}{MONTHS_SHORT[value.month - 1]} {value.year}"


def days(mask: int) -> str:
    d = mask_to_days(mask)
    if not d:
        return "Один раз"
    if d == [1, 2, 3, 4, 5]:
        return "Будни"
    if d == [6, 7]:
        return "Выходные"
    if len(d) == 7:
        return "Каждый день"
    return ", ".join(DAYS_SHORT[i - 1] for i in d)


def tariff(name: str | None) -> str:
    return TARIFF_TITLES.get(name or "", name or "—")


def entry_title(kind: str, action: str | None) -> str:
    return "Пополнение" if kind == "topup" else ACTION_TITLES.get(action or "", action or "—")


def initials(name: str) -> str:
    parts = [p for p in (name or "").split() if p]
    return ("".join(p[0] for p in parts[:2]) or "?").upper()
