"""Sozlamalar muhit o'zgaruvchilaridan (Secrets) yoki bot/.env faylidan o'qiladi."""
import os
from dataclasses import dataclass
from pathlib import Path


def _load_dotenv() -> None:
    """bot/.env mavjud bo'lsa, bo'sh muhit o'zgaruvchilarini to'ldiradi."""
    path = Path(__file__).with_name(".env")
    if not path.is_file():
        return
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        if key and not os.environ.get(key):
            os.environ[key] = value


def _int_env(name: str, default: int) -> int:
    try:
        return int(os.environ.get(name, "").strip() or default)
    except ValueError:
        return default


@dataclass(frozen=True)
class Config:
    bot_token: str
    supabase_url: str
    supabase_service_key: str
    poll_interval: float
    supabase_anon_key: str = ""
    report_hour: int = 9
    report_minute: int = 5


def load_config() -> Config:
    _load_dotenv()
    token = os.environ.get("TELEGRAM_BOT_TOKEN", "").strip()
    url = os.environ.get("SUPABASE_URL", "").strip().rstrip("/")
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()

    missing = [
        name
        for name, value in (
            ("TELEGRAM_BOT_TOKEN", token),
            ("SUPABASE_URL", url),
            ("SUPABASE_SERVICE_ROLE_KEY", key),
        )
        if not value
    ]
    if missing:
        raise SystemExit(
            "Yetishmayotgan sozlamalar (Freebuff -> Settings -> Project settings -> Secrets): "
            + ", ".join(missing)
        )

    interval = float(os.environ.get("POLL_INTERVAL", "5"))
    return Config(
        token,
        url,
        key,
        interval,
        supabase_anon_key=os.environ.get("SUPABASE_ANON_KEY", "").strip(),
        report_hour=_int_env("REPORT_HOUR", 9),
        report_minute=_int_env("REPORT_MINUTE", 5),
    )
