import asyncio
import contextlib
import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI

from .admin import routes as admin
from .api import alarms, auth, me, money
from .config import Settings, get_settings
from .db import Database
from .errors import install_error_handlers
from .jobs import jobs_loop


def create_app(settings: Settings | None = None, db: Database | None = None) -> FastAPI:
    settings = settings or get_settings()
    settings.check_for_prod()
    db = db or Database(settings.database_url)

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        if settings.is_dev and settings.database_url.startswith("sqlite"):
            await db.create_all()  # в проде схема — через Alembic
        task = asyncio.create_task(jobs_loop(db, settings)) if settings.run_jobs else None
        yield
        if task:
            task.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await task
        await db.dispose()

    app = FastAPI(
        title="Дорогой сон",
        version="0.1.0",
        description="Аккаунты, деньги (в копейках), будильники и утренние события.",
        lifespan=lifespan,
    )
    app.state.settings = settings
    app.state.db = db
    install_error_handlers(app)

    @app.get("/health", tags=["service"])
    async def health():
        return {"ok": True}

    for r in (auth.router, me.router, alarms.router, money.router):
        app.include_router(r, prefix="/api/v1")
    admin.install(app)
    return app


logging.basicConfig(level=logging.INFO)
app = create_app()
