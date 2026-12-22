"""Har kuni 07:00-09:00 orasida kelganlar hisobotini ega/direktor chatiga yuboradi."""
import asyncio
import html
import logging
from datetime import datetime, time, timezone
from zoneinfo import ZoneInfo

from aiogram import Bot
from aiogram.exceptions import TelegramBadRequest, TelegramForbiddenError

from db import DB
from notifications import TZ, group_name

logger = logging.getLogger(__name__)


def _parse_dt(value: str) -> datetime:
    return datetime.fromisoformat(value.replace("Z", "+00:00")).astimezone(TZ)


async def report_items(db: DB, center_id: str, start_utc: datetime, end_utc: datetime) -> list[dict]:
    """07:00-09:00 orasidagi birinchi tasdiqlangan kirishlarni o'quvchi bo'yicha qaytaradi."""
    rows = await db.get(
        "attendance",
        {
            "select": "id,student_id,kind,scanned_at,verification_status,voided_at",
            "center_id": f"eq.{center_id}",
            "kind": "eq.in",
            "verification_status": "eq.verified",
            "voided_at": "is.null",
            "scanned_at": f"gte.{start_utc.isoformat()}",
            "order": "scanned_at.asc",
            "limit": "500",
        },
    )
    items: list[dict] = []
    seen: set[str] = set()
    for row in rows:
        if row.get("voided_at") is not None:
            continue
        if row.get("verification_status") not in (None, "verified"):
            continue
        if row.get("kind", "in") != "in":
            continue
        sid = row["student_id"]
        if sid in seen:
            continue
        when = _parse_dt(row["scanned_at"])
        if when >= end_utc or when < start_utc:
            continue
        seen.add(sid)
        students = await db.get("students", {"select": "full_name", "id": f"eq.{sid}"})
        name = students[0]["full_name"] if students else "O'quvchi"
        group = await group_name(db, sid)
        items.append({"name": name, "group": group, "at": when, "time": when.strftime("%H:%M")})
    return items


def build_report_text(items: list[dict], report_date: str, ai_summary: str | None = None) -> str:
    lines = [
        f"📊 <b>Ertalabki davomat — {html.escape(report_date)}</b>",
        f"⏰ 07:00–09:00 orasida kelganlar: <b>{len(items)}</b> nafar",
        "",
    ]
    if not items:
        lines.append("Bu vaqt oralig'ida hech kim kirmadi.")
    else:
        for i, it in enumerate(items, 1):
            group = html.escape(it["group"]) if it["group"] else "Guruhsiz"
            lines.append(f"{i}. <b>{html.escape(it['name'])}</b> — {group} — {it['time']}")
    if ai_summary:
        lines += ["", f"🤖 <i>AI xulosasi:</i> {html.escape(ai_summary)}"]
    return "\n".join(lines)


async def ai_summary(db: DB, items: list[dict]) -> str | None:
    if not items:
        return None
    plain = "\n".join(
        f"{i}. {it['name']} — {it['group'] or 'Guruhsiz'} — {it['time']}"
        for i, it in enumerate(items, 1)
    )
    res = await db.invoke_function(
        "ai-chat",
        {
            "mode": "report",
            "messages": [
                {
                    "role": "user",
                    "content": "07:00-09:00 orasida kelganlar ro'yxati:\n" + plain,
                }
            ],
        },
    )
    if not isinstance(res, dict):
        return None
    reply = str(res.get("reply") or "").strip()
    return reply[:600] if reply else None


async def send_report(
    bot: Bot,
    db: DB,
    center_id: str,
    now: datetime | None = None,
    only_chat_id: int | None = None,
    force: bool = False,
) -> int:
    """Bitta markaz hisobotini yuboradi. Yuborilgan chatlar sonini qaytaradi."""
    now = (now or datetime.now(TZ)).astimezone(TZ)
    day = now.date().isoformat()

    if only_chat_id is None and not force:
        already = await db.get(
            "attendance_reports",
            {"select": "id", "center_id": f"eq.{center_id}", "report_date": f"eq.{day}"},
        )
        if already:
            return 0

    start_local = datetime.combine(now.date(), time(7, 0), TZ)
    end_local = datetime.combine(now.date(), time(9, 0), TZ)
    start_utc = start_local.astimezone(timezone.utc)
    end_utc = end_local.astimezone(timezone.utc)
    items = await report_items(db, center_id, start_utc, end_utc)

    if only_chat_id is not None:
        links = [{"id": None, "telegram_user_id": only_chat_id}]
    else:
        links = await db.get(
            "staff_telegram_links",
            {
                "select": "id,telegram_user_id",
                "center_id": f"eq.{center_id}",
                "is_active": "eq.true",
            },
        )
    if not links:
        return 0

    summary = await ai_summary(db, items)
    text = build_report_text(items, now.strftime("%d.%m.%Y"), summary)

    sent = 0
    for link in links:
        try:
            await bot.send_message(int(link["telegram_user_id"]), text)
            sent += 1
        except (TelegramForbiddenError, TelegramBadRequest):
            logger.info("Hisobot chatiga yuborib bo'lmadi: %s", link["telegram_user_id"])
            if link.get("id"):
                await db.patch("staff_telegram_links", {"id": f"eq.{link['id']}"}, {"is_active": False})
        except Exception:
            logger.exception("Hisobot yuborishda xato")

    if sent > 0 and only_chat_id is None:
        try:
            await db.post(
                "attendance_reports",
                {
                    "center_id": center_id,
                    "report_date": day,
                    "recipients": sent,
                    "total": len(items),
                },
                prefer="resolution=ignore-duplicates",
            )
        except Exception:
            logger.exception("Hisobot yozuvini saqlashda xato")
    return sent


async def poll_reports(bot: Bot, db: DB, cfg) -> None:
    """Har kuni REPORT_HOUR:REPORT_MINUTE dan keyin hisobotni bir marta yuboradi."""
    while True:
        try:
            now = datetime.now(TZ)
            due = (now.hour, now.minute) >= (cfg.report_hour, cfg.report_minute)
            if due:
                links = await db.get(
                    "staff_telegram_links",
                    {"select": "center_id", "is_active": "eq.true"},
                )
                centers = sorted({str(l["center_id"]) for l in links if l.get("center_id")})
                for center_id in centers:
                    await send_report(bot, db, center_id, now)
        except asyncio.CancelledError:
            raise
        except Exception:
            logger.exception("Hisobotni tekshirishda xato")
        await asyncio.sleep(20)
