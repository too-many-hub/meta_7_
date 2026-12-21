# meta_7_ — o'quv markazi davomat va boshqaruv tizimi

O'quv markazi uchun tizim: NFC orqali davomat, ota-onaga Telegram xabari, baza va boshqaruv paneli.

## Hozirgi holat (MVP)

| Qism | Papka | Holat |
|---|---|---|
| Baza: jadvallar, funksiyalar, xavfsizlik (RLS) | `supabase/migrations/0001_mvp.sql` | Yozildi, lokal Postgres'da 48/48 test o'tdi. Supabase'da hali ishga tushirilmagan |
| Telegram bot (ota-ona uchun) | `bot/` | Yozildi, soxta (mock) muhitda 32/32 test o'tdi. Haqiqiy Telegram/Supabase bilan sinalmagan |
| ESP32 + RC522 NFC | `esp32/meta7_nfc/` | Yozildi, kompilyatsiya qilinmagan |
| Flutter ilova (veb + Android) | `app/` | Hali boshlanmagan (2-bosqich) |
| Gemini AI, jadval, baholar, rag'bat | — | 2-bosqich |

To'liq reja: [docs/REJA.md](docs/REJA.md).

## Papka tuzilishi

```
bot/                      Telegram bot (Python, aiogram)
  config.py               sozlamalarni muhitdan / bot/.env dan o'qish
  db.py                   Supabase REST mijoz
  handlers.py             /start, /boglash, /farzandlarim, /davomat, /elonlar, /sozlamalar
  notifications.py        "notified=false" davomatni topib ota-onaga xabar yuborish
  main.py                 kirish nuqtasi
docs/REJA.md              mahsulot rejasi
esp32/meta7_nfc/          ESP32 + RC522 kodi (Arduino IDE)
supabase/migrations/      SQL migratsiyalar
tools/sqltest/            SQL ni lokal Postgres (PGlite) da sinash
tools/bot_mock_test.py    botni Telegram/Supabase siz sinash
```

## Tizim qanday ishlaydi

1. ESP32 karta UID sini `nfc_scan` funksiyasiga yuboradi (anon key + qurilma kaliti).
2. Baza 5 sekund ichidagi takroriy tegishni tashlab yuboradi, qolganini `in`/`out` qilib yozadi.
3. Bot `attendance` jadvalida `notified=false` yozuvlarni topadi, ota-onaga xabar yuboradi va `notified=true` qiladi.
4. Ota-ona botda farzandni F.I.Sh + guruh + ID orqali bog'laydi.

Rollar: `owner` (ega) — hamma narsa; `admin` (direktor) — faqat o'z markazi; `student` (o'quvchi/o'qituvchi) — faqat o'ziga tegishli ma'lumot. Birinchi ro'yxatdan o'tgan foydalanuvchi avtomatik `owner` bo'ladi.

## Ishga tushirish

### 1. Supabase

1. supabase.com da yangi loyiha oching.
2. SQL Editor ga `supabase/migrations/0001_mvp.sql` matnini qo'ying va Run qiling.
3. Project Settings -> API dan `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` ni oling.

### 2. Bot

Freebuff bulutida: Settings -> Project settings -> Secrets ga qo'ying:
`TELEGRAM_BOT_TOKEN`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`.

Noutbukda: `bot/.env.example` dan `bot/.env` yasab, qiymatlarni to'ldiring (bu fayl git ga tushmaydi).

```bash
python3 -m venv bot/.venv
bot/.venv/bin/pip install -r bot/requirements.txt     # Windows: bot\.venv\Scripts\pip install -r bot\requirements.txt
bot/.venv/bin/python bot/main.py
```

Botda buyruqlar: `/start`, `/boglash`, `/farzandlarim`, `/davomat`, `/elonlar`, `/sozlamalar`.

### 3. Sinovlar

```bash
# SQL (Node 18+ kerak)
cd tools/sqltest && npm install && node test.cjs && cd ../..

# Bot (soxta Telegram + soxta baza)
bot/.venv/bin/python tools/bot_mock_test.py
```

### 4. ESP32

`esp32/meta7_nfc/meta7_nfc.ino` faylini Arduino IDE da oching va boshidagi qiymatlarni almashtiring:
`WIFI_SSID`, `WIFI_PASS`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `DEVICE_KEY`.
`DEVICE_KEY` ni bazada `create_device(...)` funksiyasi orqali yaratasiz (kalit faqat hash sifatida saqlanadi).

### 5. Keyingi qadamlar

- Supabase'da migratsiyani ishga tushirib, botni haqiqiy muhitda sinash.
- Flutter ilova skeleti: kirish, rolga qarab ekran, davomat ro'yxati, qurilmani `bind_device` bilan bog'lash.
- 2-bosqich: Gemini AI yordamchi, jadval, baholar, rag'bat/jarima, onlayn darslar.
