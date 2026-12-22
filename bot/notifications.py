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


async def _student_name_and_links(db: DB, student_id: str) -> tuple[str | None, list]:
    students = await db.get(
        "students",
        {"select": "id,full_name", "id": f"eq.{student_id}"},
    )
    if not students:
        return None, []
    links = await db.get(
        "parent_links",
        {
            "select": "telegram_user_id",
            "student_id": f"eq.{student_id}",
            "notifications_enabled": "eq.true",
        },
    )
    return students[0]["full_name"], links


async def _send_to_parents(bot: Bot, links: list, text: str) -> None:
    for link in links:
        try:
            await bot.send_message(link["telegram_user_id"], text)
        except (TelegramForbiddenError, TelegramBadRequest):
            logger.info("Foydalanuvchi botni bloklagan: %s", link["telegram_user_id"])
        except Exception:
            logger.exception("Xabar yuborishda xato")


async def notify_parents(bot: Bot, db: DB, row: dict) -> None:
    name, links = await _student_name_and_links(db, row["student_id"])
    if not name or not links:
        return

    group = await group_name(db, row["student_id"])
    when = fmt_time(row["scanned_at"])
    if row["kind"] == "in":
        text = f"✅ <b>{html.escape(name)}</b> markazga kirdi.\n🕒 {when}"
    else:
        text = f"🚪 <b>{html.escape(name)}</b> markazdan chiqdi.\n🕒 {when}"
    if group:
        text += f"\n👥 {html.escape(group)}"

    await _send_to_parents(bot, links, text)


async def notify_void(bot: Bot, db: DB, row: dict) -> None:
    """Bekor qilingan yozuv haqida ota-onaga tuzatish xabarini yuboradi."""
    name, links = await _student_name_and_links(db, row["student_id"])
    if not name or not links:
        return

    when = fmt_time(row["scanned_at"])
    kind_label = "kirdi" if row["kind"] == "in" else "chiqdi"
    reason = (row.get("void_reason") or "-").strip()
    text = (
        f"❌ <b>{html.escape(name)}</b> uchun avvalgi xabar bekor qilindi: "
        f"{when} — {kind_label} deb belgilangan edi.\n"
        f"📝 Sabab: {html.escape(reason)}"
    )

    await _send_to_parents(bot, links, text)


async def poll_attendance(bot: Bot, db: DB, interval: float) -> None:
    """Har `interval` sekundda yetkazilmagan davomat yozuvlarini tekshiradi."""
    while True:
        try:
            rows = await db.get(
                "attendance",
                {
                    "select": "id,student_id,kind,scanned_at",
                    "notified": "eq.false",
                    "voided_at": "is.null",
                    "verification_status": "eq.verified",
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


async def poll_voids(bot: Bot, db: DB, interval: float) -> None:
    """Bekor qilingan davomat yozuvlari uchun ota-onaga tuzatish xabari yuboradi."""
    while True:
        try:
            rows = await db.get(
                "attendance",
                {
                    "select": "id,student_id,kind,scanned_at,void_reason",
                    "voided_at": "not.is.null",
                    "void_notified": "eq.false",
                    "order": "voided_at.asc",
                    "limit": "50",
                },
            )
            for row in rows:
                await notify_void(bot, db, row)
                await db.patch("attendance", {"id": f"eq.{row['id']}"}, {"void_notified": True})
        except asyncio.CancelledError:
            raise
        except Exception:
            logger.exception("Bekor qilingan yozuvlarni tekshirishda xato")
        await asyncio.sleep(interval)


async def poll_expire(db: DB, interval: float) -> None:
    """2 daqiqada yuz tasdiqlanmagan yozuvlarni avtomatik bekor qiladi."""
    while True:
        try:
            await db.rpc("expire_pending_attendance", {"p_limit": 100})
        except asyncio.CancelledError:
            raise
        except Exception:
            logger.exception("Muddati o'tgan yozuvlarni bekor qilishda xato")
        await asyncio.sleep(interval)
