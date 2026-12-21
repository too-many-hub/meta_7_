"""Davomat yozuvlarini kuzatib, ota-onaga Telegram orqali xabar yuboradi."""
import asyncio
import html
import logging
from datetime import datetime
from zoneinfo import ZoneInfo

from aiogram import Bot
from aiogram.exceptions import TelegramBadRequest, TelegramForbiddenError

from db import DB

TZ = ZoneInfo("Asia/Tashkent")
logger = logging.getLogger(__name__)


def fmt_time(iso: str) -> str:
    dt = datetime.fromisoformat(iso.replace("Z", "+00:00")).astimezone(TZ)
    return dt.strftime("%d.%m.%Y %H:%M")


async def group_name(db: DB, student_id: str) -> str:
    rows = await db.get(
        "group_students",
        {"select": "groups(name)", "student_id": f"eq.{student_id}"},
    )
    names = sorted(r["groups"]["name"] for r in rows if r.get("groups"))
    return ", ".join(names)


async def notify_parents(bot: Bot, db: DB, row: dict) -> None:
    students = await db.get(
        "students",
        {"select": "id,full_name", "id": f"eq.{row['student_id']}"},
    )
    if not students:
        return
    name = students[0]["full_name"]

    links = await db.get(
        "parent_links",
        {
            "select": "telegram_user_id",
            "student_id": f"eq.{row['student_id']}",
            "notifications_enabled": "eq.true",
        },
    )
    if not links:
        return

    group = await group_name(db, row["student_id"])
    when = fmt_time(row["scanned_at"])
    if row["kind"] == "in":
        text = f"✅ <b>{html.escape(name)}</b> markazga kirdi.\n🕒 {when}"
    else:
        text = f"🚪 <b>{html.escape(name)}</b> markazdan chiqdi.\n🕒 {when}"
    if group:
        text += f"\n👥 {html.escape(group)}"

    for link in links:
        try:
            await bot.send_message(link["telegram_user_id"], text)
        except (TelegramForbiddenError, TelegramBadRequest):
            logger.info("Foydalanuvchi botni bloklagan: %s", link["telegram_user_id"])
        except Exception:
            logger.exception("Xabar yuborishda xato")


async def poll_attendance(bot: Bot, db: DB, interval: float) -> None:
    """Har `interval` sekundda yetkazilmagan davomat yozuvlarini tekshiradi."""
    while True:
        try:
            rows = await db.get(
                "attendance",
                {
                    "select": "id,student_id,kind,scanned_at",
                    "notified": "eq.false",
                    "order": "scanned_at.asc",
                    "limit": "50",
                },
            )
            for row in rows:
                await notify_parents(bot, db, row)
                await db.patch("attendance", {"id": f"eq.{row['id']}"}, {"notified": True})
        except asyncio.CancelledError:
            raise
        except Exception:
            logger.exception("Davomatni tekshirishda xato")
        await asyncio.sleep(interval)
