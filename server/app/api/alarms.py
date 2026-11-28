from datetime import timedelta

from fastapi import APIRouter, Response

from ..domain import alarms as svc
from ..domain import ledger
from ..schemas import AlarmIn, AlarmOut, AlarmPatch, MorningIn, MorningOut
from .deps import NowDep, SessionDep, SettingsDep, UserDep
from .views import alarm_out, ledger_out

router = APIRouter(prefix="/alarms", tags=["alarms"])


@router.get("", response_model=list[AlarmOut])
async def list_alarms(user: UserDep, session: SessionDep, now: NowDep):
    return [alarm_out(a, now) for a in await svc.list_alarms(session, user)]


@router.post("", response_model=AlarmOut, status_code=201)
async def create_alarm(body: AlarmIn, user: UserDep, session: SessionDep, now: NowDep):
    """Нужен онбординг (скан QR) и деньги на счёте."""
    a = await svc.create_alarm(
        session, user, hour=body.hour, minute=body.minute, days=body.days, label=body.label, now=now
    )
    await session.commit()
    return alarm_out(a, now)


@router.patch("/{alarm_id}", response_model=AlarmOut)
async def patch_alarm(alarm_id: str, body: AlarmPatch, user: UserDep, session: SessionDep, now: NowDep):
    """Нельзя, пока звонит или отложен. Включить или перенести — только с деньгами на счёте."""
    a = await svc.get_alarm(session, user, alarm_id)
    await svc.update_alarm(session, user, a, body.model_dump(exclude_unset=True), now)
    await session.commit()
    return alarm_out(a, now)


@router.delete("/{alarm_id}", status_code=204)
async def delete_alarm(alarm_id: str, user: UserDep, session: SessionDep, now: NowDep):
    a = await svc.get_alarm(session, user, alarm_id)
    await svc.delete_alarm(session, a, now)
    await session.commit()
    return Response(status_code=204)


@router.post("/{alarm_id}/morning", response_model=MorningOut)
async def morning(
    alarm_id: str, body: MorningIn, user: UserDep, session: SessionDep, settings: SettingsDep, now: NowDep
):
    """Утро: встал (с QR) / ещё 10 минут / выключить / не подтвердил. Повтор с тем же ключом безопасен.
    occurred_at — время на телефоне: событие могло копиться без сети и прийти позже."""
    r = await svc.morning(
        session,
        user,
        alarm_id,
        action=body.action,
        occurred_at=body.occurred_at,
        idempotency_key=body.idempotency_key,
        qr=body.qr,
        now=now,
        skew=timedelta(seconds=settings.clock_skew_seconds),
    )
    await session.commit()
    return MorningOut(
        entry=ledger_out(r.entry),
        alarm=alarm_out(r.alarm, now) if r.alarm else None,
        balance_kop=await ledger.balance(session, user.id),
        replayed=r.replayed,
    )
