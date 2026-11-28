from fastapi import APIRouter

from ..domain import account
from ..schemas import MeOut, MePatch, QrOut, QrScanIn, TariffIn
from .deps import NowDep, SessionDep, UserDep
from .views import me_out

router = APIRouter(prefix="/me", tags=["me"])


def _qr(user) -> QrOut:
    return QrOut(qr=user.qr_secret, onboarded=user.onboarded_at is not None, pending_qr=user.pending_qr_secret)


@router.get("", response_model=MeOut)
async def get_me(user: UserDep, session: SessionDep, now: NowDep):
    return await me_out(session, user, now)


@router.patch("", response_model=MeOut)
async def patch_me(body: MePatch, user: UserDep, session: SessionDep, now: NowDep):
    if body.name is not None:
        user.name = body.name
    if body.timezone is not None:
        await account.set_timezone(session, user, body.timezone, now)
    await session.commit()
    return await me_out(session, user, now)


@router.put("/tariff", response_model=MeOut)
async def put_tariff(body: TariffIn, user: UserDep, session: SessionDep, now: NowDep):
    """Дороже — сразу, дешевле — с ближайшего понедельника."""
    account.set_tariff(user, body.tariff, now)
    await session.commit()
    return await me_out(session, user, now)


@router.get("/qr", response_model=QrOut)
async def get_qr(user: UserDep):
    """Личный код для печати."""
    return _qr(user)


@router.post("/qr/confirm", response_model=QrOut)
async def confirm_qr(body: QrScanIn, user: UserDep, session: SessionDep, now: NowDep):
    """Конец онбординга: распечатанный код отсканирован."""
    account.finish_onboarding(user, body.raw, now)
    await session.commit()
    return _qr(user)


@router.post("/qr/regenerate", response_model=QrOut)
async def regenerate_qr(user: UserDep, session: SessionDep):
    """Новый код для печати. Старый работает, пока новый не отсканирован."""
    account.start_qr_regeneration(user)
    await session.commit()
    return _qr(user)


@router.post("/qr/regenerate/confirm", response_model=QrOut)
async def confirm_regenerated_qr(body: QrScanIn, user: UserDep, session: SessionDep):
    account.confirm_qr_regeneration(user, body.raw)
    await session.commit()
    return _qr(user)


@router.delete("/qr/regenerate", response_model=QrOut)
async def cancel_regenerated_qr(user: UserDep, session: SessionDep):
    account.cancel_qr_regeneration(user)
    await session.commit()
    return _qr(user)
