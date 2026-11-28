"""Админка: HTML-страницы на шаблонах Jinja2, без JavaScript. Только для владельца сервиса."""

import csv
import io
from dataclasses import asdict, dataclass
from datetime import datetime
from pathlib import Path
from typing import Annotated
from urllib.parse import quote, urlsplit

from fastapi import APIRouter, Depends, FastAPI, Request
from fastapi.responses import FileResponse, HTMLResponse, RedirectResponse, Response
from fastapi.templating import Jinja2Templates
from markupsafe import Markup, escape
from starlette.datastructures import FormData

from ..api.deps import NowDep, SessionDep, SettingsDep
from ..config import Settings
from ..domain import funds as funds_domain
from ..domain import reports
from ..domain.funds import FormError, FundIn, PayoutIn
from ..domain.rules import split, zone
from ..models import Fund, User
from . import auth
from .fmt import ACTION_TITLES, PAYMENT_STATUS, Fmt, days, entry_title, initials, month_title, rub, rub_input, tariff

HERE = Path(__file__).parent
templates = Jinja2Templates(directory=HERE / "templates")
templates.env.filters["rub"] = rub
templates.env.globals.update(
    month_title=month_title,
    action_titles=ACTION_TITLES,
    initials=initials,
    tariff=tariff,
    days=days,
    split=split,
)

_ACTION_CHIP = {"woke": "good", "snoozed": "warn", "dismissed": "bad", "missed": "bad"}
_PAYMENT_CHIP = {"pending": "warn", "succeeded": "good", "canceled": "plain"}


def entry_chip(e) -> Markup:
    cls = "plain" if e.kind == "topup" else _ACTION_CHIP.get(e.action, "plain")
    return Markup('<span class="chip {}">{}</span>').format(cls, escape(entry_title(e.kind, e.action)))


def payment_chip(status: str) -> Markup:
    return Markup('<span class="chip {}">{}</span>').format(
        _PAYMENT_CHIP.get(status, "plain"), escape(PAYMENT_STATUS.get(status, status))
    )


templates.env.globals.update(entry_chip=entry_chip, payment_chip=payment_chip)

FLASH = {
    "fund_created": "Фонд добавлен.",
    "fund_saved": "Фонд сохранён.",
    "payout_saved": "Перечисление записано.",
    "payout_cancelled": "Запись о перечислении отменена.",
}


class LoginRequired(Exception):
    def __init__(self, next_path: str) -> None:
        self.next_path = next_path


class AdminProblem(Exception):
    def __init__(self, status: int, title: str, message: str, back: str = "/admin") -> None:
        self.status, self.title, self.message, self.back = status, title, message, back


def _enabled(settings: SettingsDep) -> None:
    if not settings.admin_enabled:
        raise AdminProblem(404, "Админка выключена", "Задай DS_ADMIN_PASSWORD, чтобы её включить.")


def _session_token(request: Request, settings: SettingsDep, now: NowDep) -> str:
    token = request.cookies.get(auth.COOKIE)
    if not auth.session_ok(settings, token, now):
        path = request.url.path + (f"?{request.url.query}" if request.url.query else "")
        raise LoginRequired(path if request.method == "GET" else "/admin")
    return token


TokenDep = Annotated[str, Depends(_session_token)]


def _same_origin(request: Request) -> None:
    origin = request.headers.get("origin")
    if origin and urlsplit(origin).netloc != request.headers.get("host", ""):
        raise AdminProblem(403, "Запрос с чужого сайта", "Форму можно отправить только со страниц админки.")


async def _checked_form(request: Request, settings: SettingsDep, token: TokenDep) -> FormData:
    _same_origin(request)
    form = await request.form()
    if not auth.csrf_ok(settings, token, form.get("csrf")):
        raise AdminProblem(403, "Форма устарела", "Обнови страницу и отправь форму ещё раз.", back=request.url.path)
    return form


FormDep = Annotated[FormData, Depends(_checked_form)]


@dataclass
class Page:
    request: Request
    settings: Settings
    now: datetime
    token: str

    @property
    def tz(self):
        return zone(self.settings.report_timezone)

    def render(self, name: str, nav: str, status_code: int = 200, **ctx) -> HTMLResponse:
        flash = FLASH.get(self.request.query_params.get("ok", ""))
        base = {
            "nav": nav,
            "csrf": auth.csrf_for(self.settings, self.token),
            "flash": flash,
            "now": self.now,
            "fmt": Fmt(self.tz, self.now),
            "tz_name": self.settings.report_timezone,
        }
        return templates.TemplateResponse(self.request, name, base | ctx, status_code=status_code)


def _page(request: Request, settings: SettingsDep, now: NowDep, token: TokenDep) -> Page:
    return Page(request, settings, now, token)


PageDep = Annotated[Page, Depends(_page)]

router = APIRouter(prefix="/admin", include_in_schema=False, dependencies=[Depends(_enabled)])


def _safe_next(value: str | None) -> str:
    v = value or ""
    if v.startswith("/admin") and not v.startswith("//") and "\\" not in v and "\n" not in v and "\r" not in v:
        return v
    return "/admin"


def _client_ip(request: Request) -> str:
    return request.client.host if request.client else "?"


@router.get("/icon-{size}.png")
async def icon(size: int):
    if size not in (64, 180):
        raise AdminProblem(404, "Нет такой картинки", "")
    return FileResponse(HERE / "static" / f"icon-{size}.png", headers={"Cache-Control": "public, max-age=86400"})


@router.get("/login", response_class=HTMLResponse)
async def login_page(request: Request, settings: SettingsDep, now: NowDep, next: str = "/admin"):
    if auth.session_ok(settings, request.cookies.get(auth.COOKIE), now):
        return RedirectResponse(_safe_next(next), status_code=303)
    return templates.TemplateResponse(request, "login.html", {"next": _safe_next(next), "login": "", "error": None})


@router.post("/login", response_class=HTMLResponse)
async def login(request: Request, settings: SettingsDep, now: NowDep):
    _same_origin(request)
    form = await request.form()
    throttle: auth.LoginThrottle = request.app.state.admin_throttle
    ip = _client_ip(request)
    login_value = str(form.get("login", ""))[:128]
    nxt = _safe_next(str(form.get("next", "")))

    def again(status: int, error: str) -> HTMLResponse:
        ctx = {"next": nxt, "login": login_value, "error": error}
        return templates.TemplateResponse(request, "login.html", ctx, status_code=status)

    wait = throttle.blocked_for(ip, now)
    if wait is not None:
        minutes = max(1, round(wait.total_seconds() / 60))
        return again(429, f"Слишком много попыток. Подожди {minutes} мин.")
    if not auth.credentials_ok(settings, login_value, str(form.get("password", ""))):
        throttle.fail(ip, now)
        return again(401, "Неверный логин или пароль")
    throttle.reset(ip)
    resp = RedirectResponse(nxt, status_code=303)
    resp.set_cookie(
        auth.COOKIE,
        auth.issue_session(settings, now),
        max_age=settings.admin_session_hours * 3600,
        httponly=True,
        secure=not settings.is_dev,
        samesite="lax",
        path="/admin",
    )
    return resp


@router.post("/logout")
async def logout(_: FormDep):
    resp = RedirectResponse("/admin/login", status_code=303)
    resp.delete_cookie(auth.COOKIE, path="/admin")
    return resp


@router.get("", response_class=HTMLResponse)
async def overview(page: PageDep, session: SessionDep):
    ov = await reports.overview(session, page.now)
    fr = await reports.funds_report(session, page.tz, page.now)
    return page.render("overview.html", "overview", ov=ov, funds=fr, cur=fr.row(fr.current))


# ---------- фонды ----------


def _empty_fund_form() -> dict:
    return {"name": "", "inn": "", "url": "", "details": "", "note": "", "active": True}


def _fund_in(form: FormData) -> FundIn:
    return FundIn(
        name=str(form.get("name", "")),
        inn=str(form.get("inn", "")),
        url=str(form.get("url", "")),
        details=str(form.get("details", "")),
        note=str(form.get("note", "")),
        active=form.get("active") == "1",
    )


async def _funds_page(
    page: Page,
    session,
    *,
    status: int = 200,
    fund_form: dict | None = None,
    fund_errors: dict | None = None,
    payout: dict | None = None,
    payout_errors: dict | None = None,
) -> HTMLResponse:
    report = await reports.funds_report(session, page.tz, page.now)
    funds = await reports.funds_with_totals(session)
    if payout is None:
        pay = page.request.query_params.get("pay", "")
        row = next((m for m in report.months if f"{m.year:04d}-{m.month:02d}" == pay), None)
        if row is None:  # по умолчанию — прошлый месяц: его перечисляют в начале следующего
            row = report.months[1] if len(report.months) > 1 else report.months[0]
        active = next((f for f, _ in funds if f.active), None) or (funds[0][0] if funds else None)
        payout = {
            "fund_id": active.id if active else "",
            "period": f"{row.year:04d}-{row.month:02d}",
            "amount": rub_input(row.remaining) if row.remaining > 0 else "",
            "paid_on": reports.today_local(page.now, page.tz).isoformat(),
            "reference": "",
            "note": "",
        }
    return page.render(
        "funds.html",
        "funds",
        status_code=status,
        report=report,
        funds=funds,
        payouts=await reports.payouts(session),
        fund_form=fund_form or _empty_fund_form(),
        fund_errors=fund_errors or {},
        payout=payout,
        payout_errors=payout_errors or {},
    )


@router.get("/funds", response_class=HTMLResponse)
async def funds_page(page: PageDep, session: SessionDep):
    return await _funds_page(page, session)


@router.post("/funds", response_class=HTMLResponse)
async def create_fund(page: PageDep, session: SessionDep, form: FormDep):
    data = _fund_in(form)
    try:
        await funds_domain.create_fund(session, data, page.now)
    except FormError as e:
        return await _funds_page(page, session, status=422, fund_form=asdict(data), fund_errors=e.errors)
    await session.commit()
    return RedirectResponse("/admin/funds?ok=fund_created#funds", status_code=303)


async def _get_fund(session, fund_id: str) -> Fund:
    f = await session.get(Fund, fund_id)
    if f is None:
        raise AdminProblem(404, "Фонд не найден", "Возможно, ссылка устарела.", back="/admin/funds")
    return f


async def _fund_total(session, fund_id: str) -> int:
    return next((t for f, t in await reports.funds_with_totals(session) if f.id == fund_id), 0)


@router.get("/funds/report.csv")
async def funds_csv(page: PageDep, session: SessionDep):
    """Для бухгалтера и фонда: Excel открывает такой файл сразу (разделитель «;», UTF-8 с BOM)."""
    report = await reports.funds_report(session, page.tz, page.now)
    buf = io.StringIO()
    w = csv.writer(buf, delimiter=";")
    w.writerow(["Месяц", "Штрафы начислены", "Оплачены", "Комиссия магазина", "Приютам", "Сервису", "Перечислено", "Осталось"])

    def money(kop: int) -> str:
        return f"{kop / 100:.2f}".replace(".", ",")

    for m in report.months:
        w.writerow(
            [f"{m.year:04d}-{m.month:02d}"]
            + [money(v) for v in (m.fines, m.paid, m.store, m.shelter, m.service, m.paid_out, m.remaining)]
        )
    y, mo = report.current
    return Response(
        "﻿" + buf.getvalue(),
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": f'attachment; filename="dorogoy-son-funds-{y:04d}-{mo:02d}.csv"'},
    )


@router.get("/funds/{fund_id}", response_class=HTMLResponse)
async def fund_page(fund_id: str, page: PageDep, session: SessionDep):
    f = await _get_fund(session, fund_id)
    form = {"name": f.name, "inn": f.inn or "", "url": f.url, "details": f.details, "note": f.note, "active": f.active}
    return page.render(
        "fund_edit.html", "funds", fund=f, total=await _fund_total(session, f.id), fund_form=form, fund_errors={}
    )


@router.post("/funds/{fund_id}", response_class=HTMLResponse)
async def save_fund(fund_id: str, page: PageDep, session: SessionDep, form: FormDep):
    f = await _get_fund(session, fund_id)
    data = _fund_in(form)
    try:
        await funds_domain.update_fund(session, f, data, page.now)
    except FormError as e:  # проверка до изменений: фонд в базе не тронут
        return page.render(
            "fund_edit.html",
            "funds",
            status_code=422,
            fund=f,
            total=await _fund_total(session, f.id),
            fund_form=asdict(data),
            fund_errors=e.errors,
        )
    await session.commit()
    return RedirectResponse("/admin/funds?ok=fund_saved#funds", status_code=303)


@router.post("/payouts", response_class=HTMLResponse)
async def record_payout(page: PageDep, session: SessionDep, form: FormDep):
    data = PayoutIn(
        fund_id=str(form.get("fund_id", "")),
        period=str(form.get("period", "")),
        amount=str(form.get("amount", "")),
        paid_on=str(form.get("paid_on", "")),
        reference=str(form.get("reference", "")),
        note=str(form.get("note", "")),
    )
    try:
        await funds_domain.record_payout(session, data, page.tz, page.now)
    except FormError as e:
        return await _funds_page(page, session, status=422, payout=asdict(data), payout_errors=e.errors)
    await session.commit()
    return RedirectResponse("/admin/funds?ok=payout_saved#payouts", status_code=303)


@router.post("/payouts/{payout_id}/cancel")
async def cancel_payout(payout_id: str, page: PageDep, session: SessionDep, _: FormDep):
    if await funds_domain.cancel_payout(session, payout_id, page.now) is None:
        raise AdminProblem(404, "Запись не найдена", "Возможно, ссылка устарела.", back="/admin/funds")
    await session.commit()
    return RedirectResponse("/admin/funds?ok=payout_cancelled#payouts", status_code=303)


# ---------- пользователи и платежи ----------

USERS_LIMIT = 100
PAYMENTS_LIMIT = 100


@router.get("/users", response_class=HTMLResponse)
async def users_page(page: PageDep, session: SessionDep, q: str = ""):
    q = q.strip()[:100]
    rows = await reports.find_users(session, q, limit=USERS_LIMIT)
    return page.render("users.html", "users", rows=rows, q=q, limit=USERS_LIMIT)


@router.get("/users/{user_id}", response_class=HTMLResponse)
async def user_page(user_id: str, page: PageDep, session: SessionDep):
    u = await session.get(User, user_id)
    if u is None:
        raise AdminProblem(404, "Пользователь не найден", "Возможно, он удалил аккаунт.", back="/admin/users")
    return page.render("user.html", "users", card=await reports.user_card(session, u))


@router.get("/payments", response_class=HTMLResponse)
async def payments_page(page: PageDep, session: SessionDep, status: str = ""):
    status = status if status in ("pending", "succeeded", "canceled") else ""
    rows = await reports.payments_page(session, status or None, limit=PAYMENTS_LIMIT)
    return page.render("payments.html", "payments", rows=rows, status=status, limit=PAYMENTS_LIMIT)


# ---------- подключение к приложению ----------

CSP = (
    "default-src 'none'; style-src 'unsafe-inline'; img-src 'self'; form-action 'self'; "
    "frame-ancestors 'none'; base-uri 'none'"
)


def install(app: FastAPI) -> None:
    app.state.admin_throttle = auth.LoginThrottle()
    app.include_router(router)

    @app.exception_handler(LoginRequired)
    async def _login(_: Request, e: LoginRequired):
        return RedirectResponse(f"/admin/login?next={quote(_safe_next(e.next_path), safe='/?=&')}", status_code=303)

    @app.exception_handler(AdminProblem)
    async def _problem(request: Request, e: AdminProblem):
        ctx = {"title": e.title, "message": e.message, "back": e.back}
        return templates.TemplateResponse(request, "error.html", ctx, status_code=e.status)

    @app.middleware("http")
    async def _admin_headers(request: Request, call_next):
        resp = await call_next(request)
        if request.url.path == "/admin" or request.url.path.startswith("/admin/"):
            resp.headers["Content-Security-Policy"] = CSP
            resp.headers["X-Frame-Options"] = "DENY"
            resp.headers["X-Content-Type-Options"] = "nosniff"
            resp.headers["Referrer-Policy"] = "same-origin"
            resp.headers["X-Robots-Tag"] = "noindex, nofollow"
            resp.headers.setdefault("Cache-Control", "no-store")
        return resp
