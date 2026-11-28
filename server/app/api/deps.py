from collections.abc import AsyncIterator
from datetime import datetime
from typing import Annotated

from fastapi import Depends, Header, Request
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import Settings
from ..domain.summary import utc_now
from ..errors import ApiError
from ..models import User
from ..security import read_token


def get_settings_dep(request: Request) -> Settings:
    return request.app.state.settings


async def get_session(request: Request) -> AsyncIterator[AsyncSession]:
    async with request.app.state.db.sessions() as session:
        yield session


def get_now() -> datetime:
    """Серверное время. В тестах подменяется."""
    return utc_now()


SessionDep = Annotated[AsyncSession, Depends(get_session)]
SettingsDep = Annotated[Settings, Depends(get_settings_dep)]
NowDep = Annotated[datetime, Depends(get_now)]


async def current_user(
    session: SessionDep, settings: SettingsDep, authorization: Annotated[str | None, Header()] = None
) -> User:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise ApiError(401, "unauthorized", "Нужен заголовок Authorization: Bearer <token>")
    user_id = read_token(settings, authorization.split(" ", 1)[1].strip())
    user = await session.get(User, user_id)
    if user is None:
        raise ApiError(401, "invalid_token", "Пользователь не найден")
    return user


UserDep = Annotated[User, Depends(current_user)]
