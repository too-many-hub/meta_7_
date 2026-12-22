"""meta_7_ Telegram bot: ota-onalarga davomat haqida xabar beradi va xodimlarga hisobot yuboradi."""
import asyncio
import logging

from aiogram import Bot, Dispatcher
from aiogram.client.default import DefaultBotProperties
from aiogram.enums import ParseMode
from aiogram.fsm.storage.memory import MemoryStorage
from aiogram.types import BotCommand

from config import load_config
from db import DB
from handlers import router
from notifications import poll_attendance, poll_expire, poll_voids
from report import poll_reports

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
logger = logging.getLogger("meta7bot")


async def main() -> None:
    cfg = load_config()
    bot = Bot(cfg.bot_token, default=DefaultBotProperties(parse_mode=ParseMode.HTML))
    db = DB(cfg.supabase_url, cfg.supabase_service_key, cfg.supabase_anon_key)

    dp = Dispatcher(storage=MemoryStorage())
    dp.include_router(router)
    dp["db"] = db

    await bot.set_my_commands(
        [
            BotCommand(command="start", description="Boshlash"),
            BotCommand(command="boglash", description="Farzandni bog'lash"),
            BotCommand(command="farzandlarim", description="Farzandlar ro'yxati"),
            BotCommand(command="davomat", description="Oxirgi davomat"),
            BotCommand(command="elonlar", description="Markaz e'lonlari"),
            BotCommand(command="sozlamalar", description="Sozlamalar"),
            BotCommand(command="ulash", description="Hisobotni ulash (xodimlar uchun)"),
            BotCommand(command="hisobot", description="7:00-9:00 hisoboti (xodimlar uchun)"),
        ]
    )

    tasks = [
        asyncio.create_task(poll_attendance(bot, db, cfg.poll_interval)),
        asyncio.create_task(poll_voids(bot, db, cfg.poll_interval)),
        asyncio.create_task(poll_expire(db, cfg.poll_interval)),
        asyncio.create_task(poll_reports(bot, db, cfg)),
    ]
    logger.info("Bot ishga tushdi")
    try:
        await dp.start_polling(bot)
    finally:
        for task in tasks:
            task.cancel()
        await db.close()
        await bot.session.close()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except (KeyboardInterrupt, SystemExit) as exc:
        if isinstance(exc, SystemExit) and exc.code:
            raise
        print("Bot to'xtatildi.")
