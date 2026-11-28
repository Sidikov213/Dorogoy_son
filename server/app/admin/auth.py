"""Вход в админку: один владелец, логин и пароль из настроек.

- Сессия — подписанный JWT в cookie (HttpOnly, SameSite=Strict, Secure вне dev). Ключ отделён от
  ключа пользовательских токенов, а смена пароля сразу завершает все старые сессии.
- Каждая форма несёт CSRF-токен, связанный с сессией; чужой сайт его не знает.
- После 5 неудачных входов с одного адреса — пауза на 15 минут.
"""

import hashlib
import hmac
from collections import defaultdict, deque
from datetime import datetime, timedelta

import jwt

from ..config import Settings

COOKIE = "ds_admin"
MAX_FAILURES = 5
FAILURE_WINDOW = timedelta(minutes=15)


def _key(settings: Settings) -> bytes:
    return hmac.new(settings.jwt_secret.encode(), b"admin-session", hashlib.sha256).digest()


def _password_tag(settings: Settings) -> str:
    raw = f"{settings.admin_login}\x00{settings.admin_password}".encode()
    return hmac.new(_key(settings), raw, hashlib.sha256).hexdigest()[:24]


def credentials_ok(settings: Settings, login: str, password: str) -> bool:
    ok_login = hmac.compare_digest(login.strip().encode(), settings.admin_login.encode())
    ok_password = hmac.compare_digest(password.encode(), settings.admin_password.encode())
    return settings.admin_enabled and ok_login and ok_password


def issue_session(settings: Settings, now: datetime) -> str:
    exp = now + timedelta(hours=settings.admin_session_hours)
    claims = {"sub": "admin", "pw": _password_tag(settings), "iat": int(now.timestamp()), "exp": int(exp.timestamp())}
    return jwt.encode(claims, _key(settings), algorithm="HS256")


def session_ok(settings: Settings, token: str | None, now: datetime) -> bool:
    if not token or not settings.admin_enabled:
        return False
    try:
        # Время проверяем сами, по серверному `now` (в тестах оно подменено), а не по часам PyJWT.
        data = jwt.decode(
            token, _key(settings), algorithms=["HS256"], options={"verify_exp": False, "verify_iat": False}
        )
    except jwt.PyJWTError:
        return False
    return (
        data.get("sub") == "admin"
        and hmac.compare_digest(str(data.get("pw", "")), _password_tag(settings))
        and int(data.get("exp", 0)) > now.timestamp()
    )


def csrf_for(settings: Settings, token: str) -> str:
    return hmac.new(_key(settings), b"csrf\x00" + token.encode(), hashlib.sha256).hexdigest()[:32]


def csrf_ok(settings: Settings, token: str, value: str | None) -> bool:
    return bool(value) and hmac.compare_digest(csrf_for(settings, token), value)


class LoginThrottle:
    """Неудачные входы по адресу. В памяти процесса: сервер один, этого хватает."""

    def __init__(self) -> None:
        self._fails: dict[str, deque[datetime]] = defaultdict(deque)

    def _trim(self, ip: str, now: datetime) -> deque[datetime]:
        q = self._fails[ip]
        while q and q[0] <= now - FAILURE_WINDOW:
            q.popleft()
        return q

    def blocked_for(self, ip: str, now: datetime) -> timedelta | None:
        q = self._trim(ip, now)
        if len(q) >= MAX_FAILURES:
            return q[0] + FAILURE_WINDOW - now
        return None

    def fail(self, ip: str, now: datetime) -> None:
        self._trim(ip, now).append(now)

    def reset(self, ip: str) -> None:
        self._fails.pop(ip, None)
