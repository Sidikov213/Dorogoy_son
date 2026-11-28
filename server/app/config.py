from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Настройки из переменных окружения (префикс DS_) или файла .env."""

    model_config = SettingsConfigDict(env_prefix="DS_", env_file=".env", extra="ignore")

    env: str = "dev"  # dev | prod
    database_url: str = "sqlite+aiosqlite:///./dorogoy_son.db"
    jwt_secret: str = "dev-secret-change-me-dev-secret-change-me"
    jwt_ttl_days: int = 30
    telegram_bot_token: str = ""  # для проверки подписи Telegram Login
    telegram_auth_max_age_s: int = 86400
    payments_webhook_secret: str = "dev-webhook-secret"
    # Сколько ждать телефон после «не подтвердил за 30 минут», прежде чем сервер сам спишет штраф:
    # телефон мог быть без сети и пришлёт событие позже.
    sync_grace_minutes: int = 360
    # Допустимое расхождение часов телефона и сервера.
    clock_skew_seconds: int = 120
    jobs_interval_seconds: int = 60
    run_jobs: bool = True
    # Админка /admin. Пустой пароль — админка выключена (404).
    admin_login: str = "admin"
    admin_password: str = ""
    admin_session_hours: int = 12
    # Месяцы в отчётах для фондов и налоговой — по этому поясу.
    report_timezone: str = "Europe/Moscow"

    @property
    def is_dev(self) -> bool:
        return self.env == "dev"

    @property
    def admin_enabled(self) -> bool:
        return bool(self.admin_password)

    def check_for_prod(self) -> None:
        """В проде не стартуем с секретами по умолчанию: ими можно подделать вход или пополнение."""
        if self.is_dev:
            return
        problems = []
        if len(self.jwt_secret) < 32 or self.jwt_secret.startswith("dev-"):
            problems.append("DS_JWT_SECRET (нужно ≥ 32 случайных символов)")
        if len(self.payments_webhook_secret) < 32 or self.payments_webhook_secret.startswith("dev-"):
            problems.append("DS_PAYMENTS_WEBHOOK_SECRET")
        if not self.telegram_bot_token:
            problems.append("DS_TELEGRAM_BOT_TOKEN")
        if self.database_url.startswith("sqlite"):
            problems.append("DS_DATABASE_URL (в проде — PostgreSQL)")
        if self.admin_password and (len(self.admin_password) < 12 or self.admin_password.startswith("dev-")):
            problems.append("DS_ADMIN_PASSWORD (≥ 12 символов или пусто, чтобы выключить админку)")
        if problems:
            raise RuntimeError("Не настроено для prod: " + ", ".join(problems))


@lru_cache
def get_settings() -> Settings:
    return Settings()
