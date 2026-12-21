"""Bot oqimini Telegram va Supabase siz, soxta (mock) muhitda sinash.

Ishga tushirish (repo ildizidan):
    bot/.venv/bin/python tools/bot_mock_test.py

Telegram o'rniga FakeSession, Supabase o'rniga FakeDB ishlatiladi.
"""
import asyncio
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "bot"))

from aiogram import Bot, Dispatcher  # noqa: E402
from aiogram.client.default import DefaultBotProperties  # noqa: E402
from aiogram.client.session.base import BaseSession  # noqa: E402
from aiogram.enums import ParseMode  # noqa: E402
from aiogram.fsm.storage.memory import MemoryStorage  # noqa: E402
from aiogram.types import CallbackQuery, Chat, Message, Update, User  # noqa: E402

from handlers import router  # noqa: E402
from notifications import notify_parents, poll_attendance  # noqa: E402

passed = 0
failed = 0


def check(name, cond, extra=""):
    global passed, failed
    if cond:
        passed += 1
        print("  PASS  " + name)
    else:
        failed += 1
        print("  FAIL  " + name + (f"  => {extra!r}" if extra != "" else ""))


# ---------------- Soxta Supabase ----------------
class FakeDB:
    def __init__(self):
        self.groups = {"g1": {"id": "g1", "name": "Matematika-1"}}
        self.group_students = [{"group_id": "g1", "student_id": "s1"}]
        self.students = [
            {"id": "s1", "full_name": "Ali Valiyev", "student_code": "M7-0001", "center_id": "c1", "is_active": True}
        ]
        self.parent_links = []
        self.attendance = []
        self.events = [
            {"id": "e1", "center_id": "c1", "title": "Ota-onalar yig'ilishi", "body": "Shanba 10:00",
             "created_at": "2026-12-21T05:00:00+00:00"}
        ]
        self._seq = 0

    @staticmethod
    def _eq(params, key):
        return params[key][3:] if key in params else None

    def _link_row(self, link):
        s = next(x for x in self.students if x["id"] == link["student_id"])
        return {**link, "students": s}

    async def get(self, table, params=None):
        params = params or {}
        if table == "group_students":
            sid = self._eq(params, "student_id")
            return [
                {"groups": {"name": self.groups[gs["group_id"]]["name"]}}
                for gs in self.group_students
                if gs["student_id"] == sid
            ]
        if table == "parent_links":
            rows = [self._link_row(l) for l in self.parent_links]
            if "telegram_user_id" in params:
                rows = [r for r in rows if r["telegram_user_id"] == int(self._eq(params, "telegram_user_id"))]
            if "student_id" in params:
                rows = [r for r in rows if r["student_id"] == self._eq(params, "student_id")]
            if params.get("notifications_enabled") == "eq.true":
                rows = [r for r in rows if r["notifications_enabled"]]
            return rows
        if table == "students":
            rows = list(self.students)
            if "student_code" in params:
                rows = [r for r in rows if r["student_code"] == self._eq(params, "student_code")]
            if "id" in params:
                rows = [r for r in rows if r["id"] == self._eq(params, "id")]
            if params.get("is_active") == "eq.true":
                rows = [r for r in rows if r["is_active"]]
            return rows
        if table == "attendance":
            rows = list(self.attendance)
            if params.get("notified") == "eq.false":
                rows = [r for r in rows if not r["notified"]]
            if "student_id" in params:
                rows = [r for r in rows if r["student_id"] == self._eq(params, "student_id")]
            if "id" in params:
                rows = [r for r in rows if r["id"] == self._eq(params, "id")]
            desc = params.get("order", "").endswith(".desc")
            rows.sort(key=lambda r: r["scanned_at"], reverse=desc)
            if "limit" in params:
                rows = rows[: int(params["limit"])]
            return rows
        if table == "events":
            raw = self._eq(params, "center_id") or ""
            ids = raw.removeprefix("in.(").removesuffix(")").split(",") if raw.startswith("in.") else []
            rows = [e for e in self.events if not ids or e["center_id"] in ids]
            rows.sort(key=lambda e: e["created_at"], reverse=params.get("order", "").endswith(".desc"))
            if "limit" in params:
                rows = rows[: int(params["limit"])]
            return rows
        raise AssertionError(f"FakeDB.get: noma'lum jadval {table}")

    async def post(self, table, data, params=None, prefer=None):
        if table == "parent_links":
            rows = data if isinstance(data, list) else [data]
            for d in rows:
                if not any(
                    l["telegram_user_id"] == d["telegram_user_id"] and l["student_id"] == d["student_id"]
                    for l in self.parent_links
                ):
                    self._seq += 1
                    self.parent_links.append(
                        {
                            "id": f"l{self._seq}",
                            "telegram_user_id": d["telegram_user_id"],
                            "student_id": d["student_id"],
                            "notifications_enabled": True,
                            "created_at": datetime.now(timezone.utc).isoformat(),
                        }
                    )
            return []
        raise AssertionError(f"FakeDB.post: noma'lum jadval {table}")

    async def patch(self, table, params, data):
        if table == "parent_links":
            tg = int(self._eq(params, "telegram_user_id"))
            for l in self.parent_links:
                if l["telegram_user_id"] == tg:
                    l.update(data)
            return []
        if table == "attendance":
            aid = self._eq(params, "id")
            for a in self.attendance:
                if a["id"] == aid:
                    a.update(data)
            return []
        raise AssertionError(f"FakeDB.patch: noma'lum jadval {table}")

    async def close(self):
        pass


# ---------------- Soxta Telegram ----------------
class FakeSession(BaseSession):
    def __init__(self):
        super().__init__()
        self.calls = []

    async def close(self):
        pass

    async def stream_content(self, *args, **kwargs):
        yield b""

    async def make_request(self, bot, method, timeout=None):
        self.calls.append(method)
        name = type(method).__name__
        if name == "SendMessage":
            return Message(
                message_id=len(self.calls),
                date=datetime.now(timezone.utc),
                chat=Chat(id=int(method.chat_id), type="private"),
                text=method.text,
                bot=bot,
            )
        if name == "EditMessageText":
            return Message(
                message_id=1,
                date=datetime.now(timezone.utc),
                chat=Chat(id=1001, type="private"),
                text=method.text,
                bot=bot,
            )
        if name == "AnswerCallbackQuery":
            return True
        raise AssertionError(f"Kutilmagan Telegram API: {name}")


_ids = {"msg": 0, "upd": 0}


def make_msg(text, uid=1001):
    _ids["msg"] += 1
    return Message(
        message_id=_ids["msg"],
        date=datetime.now(timezone.utc),
        chat=Chat(id=uid, type="private"),
        from_user=User(id=uid, is_bot=False, first_name="Test"),
        text=text,
    )


async def send(dp, bot, session, text, uid=1001):
    start = len(session.calls)
    _ids["upd"] += 1
    await dp.feed_update(bot, Update(update_id=_ids["upd"], message=make_msg(text, uid)))
    return [c for c in session.calls[start:] if type(c).__name__ == "SendMessage"]


async def press(dp, bot, session, data, uid=1001):
    start = len(session.calls)
    _ids["upd"] += 1
    cb = CallbackQuery(
        id=str(_ids["upd"]),
        from_user=User(id=uid, is_bot=False, first_name="Test"),
        chat_instance="test",
        data=data,
        message=make_msg("tugma", uid),
    )
    await dp.feed_update(bot, Update(update_id=_ids["upd"], callback_query=cb))
    return session.calls[start:]


async def main():
    db = FakeDB()
    session = FakeSession()
    bot = Bot("42:TEST", session=session, default=DefaultBotProperties(parse_mode=ParseMode.HTML))
    dp = Dispatcher(storage=MemoryStorage())
    dp.include_router(router)
    dp["db"] = db

    print("\n[1] /start va farzandni bog'lash")
    out = await send(dp, bot, session, "/start")
    check("/start javob beradi", out and "xush kelibsiz" in out[-1].text, out and out[-1].text)

    out = await send(dp, bot, session, "/boglash")
    check("1/3 qadami", "1/3" in out[-1].text, out[-1].text)
    out = await send(dp, bot, session, "Ali Valiyev")
    check("2/3 qadami", "2/3" in out[-1].text, out[-1].text)
    out = await send(dp, bot, session, "Matematika-1")
    check("3/3 qadami", "3/3" in out[-1].text, out[-1].text)
    out = await send(dp, bot, session, "M7-0001")
    check("ID to'g'ri bo'lsa bog'lanadi", "muvaffaqiyatli bog'landi" in out[-1].text, out[-1].text)
    check("parent_links ga yozildi", len(db.parent_links) == 1 and db.parent_links[0]["telegram_user_id"] == 1001)

    print("\n[2] Farzandlar ro'yxati")
    out = await send(dp, bot, session, "/farzandlarim")
    check("farzand nomi va guruhi ko'rinadi", "Ali Valiyev" in out[-1].text and "Matematika-1" in out[-1].text, out[-1].text)

    print("\n[3] Kelish/ketish xabari")
    db.attendance.append(
        {"id": "a1", "student_id": "s1", "kind": "in", "scanned_at": "2026-12-21T05:10:00+00:00", "notified": False}
    )
    db.attendance.append(
        {"id": "a2", "student_id": "s1", "kind": "out", "scanned_at": "2026-12-21T08:30:00+00:00", "notified": False}
    )
    start = len(session.calls)
    task = asyncio.create_task(poll_attendance(bot, db, 0.05))
    await asyncio.sleep(0.4)
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass
    sent = [c for c in session.calls[start:] if type(c).__name__ == "SendMessage"]
    check("poll 2 ta xabar yubordi", len(sent) == 2, [c.text for c in sent])
    check("kirish xabari", sent and "kirdi" in sent[0].text and "Ali Valiyev" in sent[0].text, sent and sent[0].text)
    check("chiqish xabari", len(sent) > 1 and "chiqdi" in sent[1].text, len(sent) > 1 and sent[1].text)
    check("vaqt Toshkent bo'yicha (10:10)", "10:10" in sent[0].text, sent[0].text)
    check("guruh xabarda bor", "Matematika-1" in sent[0].text, sent[0].text)
    check("xabar 1001 ga ketdi", all(int(c.chat_id) == 1001 for c in sent))
    check("yozuvlar notified=true bo'ldi", all(a["notified"] for a in db.attendance))

    print("\n[4] /davomat va /elonlar")
    out = await send(dp, bot, session, "/davomat")
    check("/davomat yozuvlarni ko'rsatadi", "Kirdi" in out[-1].text and "Chiqdi" in out[-1].text, out[-1].text)
    out = await send(dp, bot, session, "/elonlar")
    check("/elonlar e'lonni ko'rsatadi", "Ota-onalar" in out[-1].text and "Shanba 10:00" in out[-1].text, out[-1].text)

    print("\n[5] Sozlamalar: bildirishnomani o'chirish")
    out = await send(dp, bot, session, "/sozlamalar")
    check("sozlamalar yoqilgan deb ko'rsatadi", "yoqilgan" in out[-1].text, out[-1].text)
    calls = await press(dp, bot, session, "notif_toggle")
    check("toggle callback javob berdi", any(type(c).__name__ == "AnswerCallbackQuery" for c in calls))
    check("parent_links notifications_enabled=false", db.parent_links[0]["notifications_enabled"] is False)
    edit = next(c for c in calls if type(c).__name__ == "EditMessageText")
    check("xabar 'o'chirilgan' ga yangilandi", "o‘chirilgan" in edit.text, edit.text)

    db.attendance.append(
        {"id": "a3", "student_id": "s1", "kind": "in", "scanned_at": "2026-12-22T05:10:00+00:00", "notified": False}
    )
    start = len(session.calls)
    task = asyncio.create_task(poll_attendance(bot, db, 0.05))
    await asyncio.sleep(0.3)
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass
    sent = [c for c in session.calls[start:] if type(c).__name__ == "SendMessage"]
    check("o'chirilganda xabar yuborilmaydi", len(sent) == 0, [c.text for c in sent])
    check("yozuv baribir notified=true bo'ldi", db.attendance[-1]["notified"] is True)

    print("\n[6] Xato ID, /bekor, tugma va noma'lum matn")
    out = await send(dp, bot, session, "/boglash", uid=2002)
    await send(dp, bot, session, "Bek Valiyev", uid=2002)
    await send(dp, bot, session, "Matematika-1", uid=2002)
    out = await send(dp, bot, session, "M7-9999", uid=2002)
    check("noto'g'ri ID rad etiladi", "topilmadi" in out[-1].text, out[-1].text)
    check("xato urinishdan keyin bog'lanish yaratilmadi", len(db.parent_links) == 1)
    out = await send(dp, bot, session, "/bekor", uid=2002)
    check("/bekor ishlaydi", "Bekor qilindi" in out[-1].text, out[-1].text)

    db.students.append(
        {"id": "s2", "full_name": "Bek Valiyev", "student_code": "M7-0002", "center_id": "c1", "is_active": True}
    )
    db.group_students.append({"group_id": "g1", "student_id": "s2"})
    out = await send(dp, bot, session, "/boglash", uid=2002)
    await send(dp, bot, session, "Bek Valiyev", uid=2002)
    out = await send(dp, bot, session, "Matematika-1", uid=2002)
    out = await send(dp, bot, session, "M7-0002", uid=2002)
    check("ikkinchi ota-ona ikkinchi farzandni bog'ladi", "muvaffaqiyatli bog'landi" in out[-1].text, out[-1].text)

    out = await send(dp, bot, session, "/boglash", uid=2002)
    await send(dp, bot, session, "Bek Valiyev", uid=2002)
    # guruhni noto'g'ri yozamiz
    await send(dp, bot, session, "Ingliz-9", uid=2002)
    out = await send(dp, bot, session, "M7-0002", uid=2002)
    check("guruh mos kelmasa qayta so'raydi", "Guruh nomi mos kelmadi" in out[-1].text, out[-1].text)
    await send(dp, bot, session, "/bekor", uid=2002)

    calls = await press(dp, bot, session, "link", uid=3003)
    sent = [c for c in calls if type(c).__name__ == "SendMessage"]
    check("tugma bosilganda 1/3 qadami", sent and "1/3" in sent[0].text, sent and sent[0].text)
    await send(dp, bot, session, "/bekor", uid=3003)

    out = await send(dp, bot, session, "salom", uid=4004)
    check("noma'lum matnga yordam javobi", "Buyruqni tanlang" in out[-1].text, out[-1].text)
    out = await send(dp, bot, session, "/farzandlarim", uid=4004)
    check("bog'lanmagan foydalanuvchiga tugma beriladi", "Hali farzand bog'lanmagan" in out[-1].text, out[-1].text)

    out = await send(dp, bot, session, "/start", uid=5005)
    check("barcha javoblarda HTML parse rejimi ishlaydi (xato yo'q)", bool(out))

    await session.close()
    await db.close()
    print(f"\nNatija: {passed} PASS, {failed} FAIL")
    return failed


if __name__ == "__main__":
    sys.exit(1 if asyncio.run(main()) else 0)
