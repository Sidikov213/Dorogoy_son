from fastapi import APIRouter

from ..domain.account import upsert_telegram_user
from ..errors import ApiError
from ..schemas import DevLoginIn, TelegramLoginIn, TokenOut
from ..security import check_telegram_login, issue_token
from .deps import NowDep, SessionDep, SettingsDep
from .views import user_out

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/telegram", response_model=TokenOut)
async def login_telegram(body: TelegramLoginIn, session: SessionDep, settings: SettingsDep, now: NowDep):
    """Вход через виджет Telegram Login: сервер проверяет подпись бота и выдаёт токен сессии."""
    check_telegram_login(settings, body.model_dump(), now)
    name = " ".join(x for x in (body.first_name, body.last_name) if x)
    user = await upsert_telegram_user(session, telegram_id=body.id, name=name, username=body.username, now=now)
    await session.commit()
    token, exp = issue_token(settings, user.id, now)
    return TokenOut(token=token, expires_at=exp, user=user_out(user))


@router.post("/dev", response_model=TokenOut)
async def login_dev(body: DevLoginIn, session: SessionDep, settings: SettingsDep, now: NowDep):
    """Вход без Telegram — только в режиме разработки (DS_ENV=dev)."""
    if not settings.is_dev:
        raise ApiError(404, "not_found", "Not Found")
    user = await upsert_telegram_user(
        session, telegram_id=body.telegram_id, name=body.name, username=body.username, now=now
    )
    await session.commit()
    token, exp = issue_token(settings, user.id, now)
    return TokenOut(token=token, expires_at=exp, user=user_out(user))
