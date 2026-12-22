"""Ota-ona uchun bot buyruqlari va farzandni bog'lash jarayoni."""
import html
import logging
from datetime import datetime
from zoneinfo import ZoneInfo

from aiogram import F, Router
from aiogram.filters import Command, CommandObject, CommandStart
from aiogram.fsm.context import FSMContext
from aiogram.fsm.state import State, StatesGroup
from aiogram.types import CallbackQuery, InlineKeyboardButton, InlineKeyboardMarkup, Message

from db import DB
from report import send_report

router = Router()
TZ = ZoneInfo("Asia/Tashkent")
MAX_CHILDREN = 10


class LinkForm(StatesGroup):
    full_name = State()
    group = State()
    code = State()


def norm(text: str) -> str:
    return " ".join((text or "").lower().split())


def fmt_time(iso: str) -> str:
    dt = datetime.fromisoformat(iso.replace("Z", "+00:00")).astimezone(TZ)
    return dt.strftime("%d.%m.%Y %H:%M")


def link_kb() -> InlineKeyboardMarkup:
    return InlineKeyboardMarkup(
        inline_keyboard=[[InlineKeyboardButton(text="➕ Farzandni bog'lash", callback_data="link")]]
    )


def settings_kb(enabled: bool) -> InlineKeyboardMarkup:
    label = "🔕 Bildirishnomalarni o'chirish" if enabled else "🔔 Bildirishnomalarni yoqish"
    return InlineKeyboardMarkup(inline_keyboard=[[InlineKeyboardButton(text=label, callback_data="notif_toggle")]])


def settings_text(enabled: bool) -> str:
    return (
        "⚙️ <b>Sozlamalar</b>\n\n"
        f"Kelish/ketish bildirishnomalari: <b>{'yoqilgan' if enabled else 'o‘chirilgan'}</b>"
    )


async def student_groups(db: DB, student_id: str) -> list[str]:
    rows = await db.get(
        "group_students",
        {"select": "groups(name)", "student_id": f"eq.{student_id}"},
    )
    return sorted(r["groups"]["name"] for r in rows if r.get("groups"))


async def get_links(db: DB, telegram_user_id: int) -> list:
    return await db.get(
        "parent_links",
        {
            "select": "id,student_id,notifications_enabled,students(full_name,student_code,center_id)",
            "telegram_user_id": f"eq.{telegram_user_id}",
            "order": "created_at.asc",
        },
    )


@router.message(CommandStart())
async def cmd_start(message: Message, state: FSMContext) -> None:
    await state.clear()
    await message.answer(
        "Assalomu alaykum! <b>meta_7_</b> botiga xush kelibsiz.\n\n"
        "Bu bot orqali farzandingizning markazga kelishi va ketishi haqida xabar olasiz.\n\n"
        "Farzandni bog'lash uchun tugmani bosing yoki /boglash buyrug'ini yuboring.\n\n"
        "Buyruqlar:\n"
        "/boglash — farzandni bog'lash\n"
        "/farzandlarim — farzandlar ro'yxati\n"
        "/davomat — oxirgi kelish/ketish yozuvlari\n"
        "/elonlar — markaz e'lonlari\n"
        "/sozlamalar — bildirishnomalar\n\n"
        "Xodimlar uchun: /ulash KOD — 7:00–9:00 hisobotini ulash, /hisobot — hozir ko'rish.",
        reply_markup=link_kb(),
    )


@router.message(Command("boglash"))
async def cmd_link(message: Message, state: FSMContext) -> None:
    await start_link(message, state)


@router.callback_query(F.data == "link")
async def on_link_button(cb: CallbackQuery, state: FSMContext) -> None:
    await cb.answer()
    await start_link(cb.message, state)


async def start_link(target: Message, state: FSMContext) -> None:
    await state.clear()
    await state.set_state(LinkForm.full_name)
    await target.answer(
        "1/3. Farzandning <b>F.I.Sh</b> ni markazdagi ro'yxatdagidek yozing.\n"
        "Masalan: <i>Ali Valiyev</i>\n\n"
        "Bekor qilish: /bekor"
    )


@router.message(Command("bekor"))
async def cmd_cancel(message: Message, state: FSMContext) -> None:
    await state.clear()
    await message.answer("Bekor qilindi.")


@router.message(LinkForm.full_name, F.text, ~F.text.startswith("/"))
async def on_full_name(message: Message, state: FSMContext) -> None:
    text = " ".join((message.text or "").split())
    if len(text) < 3:
        await message.answer("Iltimos, farzandning to'liq F.I.Sh ni yozing.")
        return
    await state.update_data(full_name=text)
    await state.set_state(LinkForm.group)
    await message.answer(
        "2/3. Farzand o'qiyotgan <b>guruh nomini</b> yozing.\n"
        "Masalan: <i>Matematika-1</i>"
    )


@router.message(LinkForm.group, F.text, ~F.text.startswith("/"))
async def on_group(message: Message, state: FSMContext) -> None:
    text = " ".join((message.text or "").split())
    if not text:
        await message.answer("Guruh nomini yozing.")
        return
    await state.update_data(group=text)
    await state.set_state(LinkForm.code)
    await message.answer(
        "3/3. Farzandga biriktirilgan <b>ID raqamni</b> yozing.\n"
        "Masalan: <i>M7-0001</i>"
    )


@router.message(LinkForm.code, F.text, ~F.text.startswith("/"))
async def on_code(message: Message, state: FSMContext, db: DB) -> None:
    code = " ".join((message.text or "").split())
    data = await state.get_data()
    tg_id = message.from_user.id

    rows = await db.get(
        "students",
        {
            "select": "id,full_name,student_code",
            "student_code": f"eq.{code}",
            "is_active": "eq.true",
        },
    )
    match = next((s for s in rows if norm(s["full_name"]) == norm(data.get("full_name", ""))), None)
    if not match:
        await message.answer(
            "❌ Bu ID va F.I.Sh bo'yicha o'quvchi topilmadi.\n"
            "ID ni tekshirib qaytadan yozing yoki markazga murojaat qiling.\n"
            "Bekor qilish: /bekor"
        )
        return

    groups = await student_groups(db, match["id"])
    if norm(data.get("group", "")) not in {norm(g) for g in groups}:
        await state.set_state(LinkForm.group)
        await message.answer(
            "❌ Guruh nomi mos kelmadi. Guruh nomini qaytadan yozing."
        )
        return

    existing = await get_links(db, tg_id)
    if len(existing) >= MAX_CHILDREN and all(l["student_id"] != match["id"] for l in existing):
        await state.clear()
        await message.answer("Bog'lanish mumkin bo'lgan farzandlar soni to'ldi.")
        return

    if not any(l["student_id"] == match["id"] for l in existing):
        await db.post(
            "parent_links",
            {"telegram_user_id": tg_id, "student_id": match["id"]},
            prefer="resolution=ignore-duplicates",
        )

    await state.clear()
    await message.answer(
        f"✅ <b>{html.escape(match['full_name'])}</b> muvaffaqiyatli bog'landi.\n"
        f"👥 Guruh: {html.escape(', '.join(groups))}\n"
        f"🆔 ID: <code>{html.escape(match['student_code'])}</code>\n\n"
        "Endi farzandingizning kelishi va ketishi haqida xabar olasiz.\n"
        "/farzandlarim — ro'yxat, /davomat — oxirgi yozuvlar"
    )


@router.message(Command("farzandlarim"))
async def cmd_children(message: Message, db: DB) -> None:
    links = await get_links(db, message.from_user.id)
    if not links:
        await message.answer(
            "Hali farzand bog'lanmagan. Bog'lash uchun tugmani bosing.",
            reply_markup=link_kb(),
        )
        return

    blocks = []
    for link in links:
        s = link["students"]
        groups = await student_groups(db, link["student_id"])
        status = "🔔 xabar yoqilgan" if link["notifications_enabled"] else "🔕 xabar o'chirilgan"
        blocks.append(
            f"• <b>{html.escape(s['full_name'])}</b>\n"
            f"  🆔 ID: <code>{html.escape(s['student_code'])}</code>\n"
            f"  👥 Guruh: {html.escape(', '.join(groups) or '—')}\n"
            f"  {status}"
        )
    await message.answer("👨‍👩‍👧 <b>Farzandlaringiz</b>\n\n" + "\n\n".join(blocks))


@router.message(Command("davomat"))
async def cmd_attendance(message: Message, db: DB) -> None:
    links = await get_links(db, message.from_user.id)
    if not links:
        await message.answer(
            "Hali farzand bog'lanmagan. Bog'lash uchun tugmani bosing.",
            reply_markup=link_kb(),
        )
        return

    for link in links:
        s = link["students"]
        rows = await db.get(
            "attendance",
            {
                "select": "kind,scanned_at",
                "student_id": f"eq.{link['student_id']}",
                "order": "scanned_at.desc",
                "limit": "10",
            },
        )
        if rows:
            lines = [
                f"{'🟢 Kirdi' if r['kind'] == 'in' else '🔴 Chiqdi'} — {fmt_time(r['scanned_at'])}"
                for r in rows
            ]
        else:
            lines = ["Hozircha yozuvlar yo'q."]
        await message.answer(
            f"📅 <b>{html.escape(s['full_name'])}</b> — oxirgi davomat:\n" + "\n".join(lines)
        )


@router.message(Command("elonlar"))
async def cmd_events(message: Message, db: DB) -> None:
    links = await get_links(db, message.from_user.id)
    if not links:
        await message.answer(
            "Hali farzand bog'lanmagan. Bog'lash uchun tugmani bosing.",
            reply_markup=link_kb(),
        )
        return

    center_ids = sorted({l["students"]["center_id"] for l in links if l["students"].get("center_id")})
    if not center_ids:
        await message.answer("Hozircha e'lonlar yo'q.")
        return

    rows = await db.get(
        "events",
        {
            "select": "title,body,created_at",
            "center_id": f"in.({','.join(center_ids)})",
            "order": "created_at.desc",
            "limit": "5",
        },
    )
    if not rows:
        await message.answer("Hozircha e'lonlar yo'q.")
        return

    blocks = []
    for e in rows:
        text = f"📢 <b>{html.escape(e['title'])}</b>\n{fmt_time(e['created_at'])}"
        if e.get("body"):
            text += f"\n{html.escape(e['body'])}"
        blocks.append(text)
    await message.answer("\n\n".join(blocks))


@router.message(Command("sozlamalar"))
async def cmd_settings(message: Message, db: DB) -> None:
    links = await db.get(
        "parent_links",
        {"select": "notifications_enabled", "telegram_user_id": f"eq.{message.from_user.id}"},
    )
    if not links:
        await message.answer(
            "Hali farzand bog'lanmagan. Bog'lash uchun tugmani bosing.",
            reply_markup=link_kb(),
        )
        return
    enabled = any(l["notifications_enabled"] for l in links)
    await message.answer(settings_text(enabled), reply_markup=settings_kb(enabled))


@router.callback_query(F.data == "notif_toggle")
async def on_notif_toggle(cb: CallbackQuery, db: DB) -> None:
    tg_id = cb.from_user.id
    links = await db.get(
        "parent_links",
        {"select": "notifications_enabled", "telegram_user_id": f"eq.{tg_id}"},
    )
    if not links:
        await cb.answer("Avval farzandni bog'lang.", show_alert=True)
        return
    new_value = not any(l["notifications_enabled"] for l in links)
    await db.patch(
        "parent_links",
        {"telegram_user_id": f"eq.{tg_id}"},
        {"notifications_enabled": new_value},
    )
    await cb.answer("Yoqildi" if new_value else "O'chirildi")
    await cb.message.edit_text(settings_text(new_value), reply_markup=settings_kb(new_value))


@router.message(Command("ulash"))
async def cmd_link_report(message: Message, command: CommandObject, db: DB) -> None:
    code = (command.args or "").strip()
    if not code:
        await message.answer(
            "Ilovada <b>Boshqa → Davomat → Hisobotni ulash</b> bo'limidan 6 xonali kod oling, "
            "keyin shu yerga yozing:\n<code>/ulash 123456</code>"
        )
        return
    try:
        res = await db.rpc(
            "link_report_chat",
            {"p_code": code, "p_telegram_user_id": message.from_user.id},
        )
    except Exception:
        logging.getLogger("meta7bot").exception("Hisobotni ulashda xato")
        await message.answer("Hozir ulab bo'lmadi. Birozdan keyin qayta urinib ko'ring.")
        return
    if not isinstance(res, dict) or res.get("status") != "ok":
        code_msg = (res or {}).get("message") if isinstance(res, dict) else ""
        reasons = {
            "code_invalid": "Kod topilmadi. Kodni tekshirib qaytadan yozing.",
            "code_used": "Bu kod avval ishlatilgan. Ilovadan yangi kod oling.",
            "code_expired": "Kodning muddati tugagan. Ilovadan yangi kod oling.",
            "not_allowed": "Bu kod faqat markaz egasi yoki direktori uchun.",
        }
        await message.answer("❌ " + reasons.get(code_msg, "Kod qabul qilinmadi. Yangi kod oling."))
        return
    await message.answer(
        f"✅ Hisobot ulandi.\n"
        f"🏢 Markaz: <b>{html.escape(str(res.get('center_name') or ''))}</b>\n"
        f"👤 {html.escape(str(res.get('full_name') or ''))}\n\n"
        "Har kuni <b>09:05</b> da 07:00–09:00 orasida kelganlar ro'yxati shu chatga yuboriladi.\n"
        "Hozir ko'rish uchun: /hisobot"
    )


@router.message(Command("hisobot"))
async def cmd_report(message: Message, db: DB) -> None:
    links = await db.get(
        "staff_telegram_links",
        {
            "select": "center_id",
            "telegram_user_id": f"eq.{message.from_user.id}",
            "is_active": "eq.true",
        },
    )
    if not links:
        await message.answer(
            "Hisobot hali ulanmagan. Ilovada <b>Boshqa → Davomat → Hisobotni ulash</b> bo'limidan "
            "kod olib, <code>/ulash KOD</code> deb yozing."
        )
        return
    if message.bot is None:
        return
    for link in links:
        await send_report(
            message.bot,
            db,
            str(link["center_id"]),
            only_chat_id=message.from_user.id,
            force=True,
        )


@router.message(F.text)
async def fallback(message: Message) -> None:
    await message.answer(
        "Buyruqni tanlang yoki farzandni bog'lash uchun tugmani bosing.\n"
        "/boglash /farzandlarim /davomat /elonlar /sozlamalar\n"
        "Xodimlar uchun: /ulash KOD /hisobot",
        reply_markup=link_kb(),
    )
