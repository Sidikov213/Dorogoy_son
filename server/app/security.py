"""Токены сессии и проверка входа через Telegram."""

import hashlib
import hmac
from datetime import datetime, timedelta

import jwt

from .config import Settings
from .errors import ApiError


def issue_token(settings: Settings, user_id: str, now: datetime) -> tuple[str, datetime]:
    exp = now + timedelta(days=settings.jwt_ttl_days)
    token = jwt.encode({"sub": user_id, "iat": int(now.timestamp()), "exp": int(exp.timestamp())}, settings.jwt_secret, algorithm="HS256")
    return token, exp


def read_token(settings: Settings, token: str) -> str:
    try:
        data = jwt.decode(token, settings.jwt_secret, algorithms=["HS256"])
    except jwt.ExpiredSignatureError as e:
        raise ApiError(401, "token_expired", "Сессия истекла, войди заново") from e
    except jwt.PyJWTError as e:
        raise ApiError(401, "invalid_token", "Неверный токен") from e
    return str(data["sub"])


def check_telegram_login(settings: Settings, fields: dict, now: datetime) -> None:
    """Подпись виджета Telegram Login: HMAC-SHA256 от строки полей, ключ — SHA256(токен бота).
    https://core.telegram.org/widgets/login#checking-authorization"""
    if not settings.telegram_bot_token:
        raise ApiError(503, "telegram_not_configured", "Вход через Telegram не настроен на сервере")
    received = fields.get("hash") or ""
    pairs = sorted((k, v) for k, v in fields.items() if k != "hash" and v is not None)
    data_check = "\n".join(f"{k}={v}" for k, v in pairs)
    secret = hashlib.sha256(settings.telegram_bot_token.encode()).digest()
    expected = hmac.new(secret, data_check.encode(), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(expected, received):
        raise ApiError(401, "invalid_telegram_login", "Подпись Telegram не сошлась")
    if now.timestamp() - int(fields["auth_date"]) > settings.telegram_auth_max_age_s:
        raise ApiError(401, "telegram_login_expired", "Данные входа устарели, войди заново")
