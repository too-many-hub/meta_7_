# meta_7_ — o'quv markazi davomat va boshqaruv tizimi

O'quv markazi uchun tizim: NFC orqali davomat, ota-onaga Telegram xabari, baza va boshqaruv paneli.

## Hozirgi holat (MVP)

| Qism | Papka | Holat |
|---|---|---|
| Baza: jadvallar, funksiyalar, xavfsizlik (RLS) | `supabase/migrations/0001_mvp.sql` | Yozildi, lokal Postgres'da 48/48 test o'tdi. Supabase'da hali ishga tushirilmagan |
| Telegram bot (ota-ona uchun) | `bot/` | Yozildi, soxta (mock) muhitda 32/32 test o'tdi. Haqiqiy Telegram/Supabase bilan sinalmagan |
| ESP32 + RC522 NFC | `esp32/meta7_nfc/` | Yozildi, kompilyatsiya qilinmagan |
| Flutter ilova (veb + Android) | `app/` | Ro'yxatdan o'tish, kirish, qurilmaga bog'lash, rol bo'yicha bosh ekran. Ega/direktor uchun: boshqaruv paneli (jonli davomat), o'quvchi, guruh, qurilma va e'lon qo'shish/tahrirlash/o'chirish. Qishki mavsum dizayni |
| 2-bosqich poydevori | `supabase/migrations/0004_full_schema.sql` | Jadval, sessiya, baho, rag'bat/jarima, ticket, onlayn dars, AI chat, audit log jadvallari va RLS; o'qituvchi filtri; realtime |
| Gemini AI, jadval, baholar, rag'bat ekranlari | — | 2-bosqich (keyingi qadam) |

To'liq reja: [docs/REJA.md](docs/REJA.md).

## Papka tuzilishi

```
app/                      Flutter ilova (Android + veb)
  lib/main.dart           kirish nuqtasi, AuthGate (kirgan/kirmagan bo'yicha ekran)
  lib/config.dart         SUPABASE_URL va SUPABASE_ANON_KEY (--dart-define orqali)
  lib/device.dart         1 qurilma = 1 hisob (qurilma raqami + bind_device)
  lib/errors.dart         xato xabarlari o'zbekcha
  lib/format.dart         vaqt va rol nomlari
  lib/theme.dart          mavsum/tadbir mavzulari (qish, bahor, yoz, kuz, tadbir) va fon
  lib/widgets/            umumiy kichik vidjetlar (davomat qatori, xato/qayta urinish)
  lib/screens/            login, register, home (menyu), dashboard, students, groups, devices, events
  run.ps1                 ilovani app\.env dagi kalitlar bilan ishga tushirish
  .env.example            namuna (app\.env git ga tushmaydi)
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
2. SQL Editor ga quyidagilarni shu tartibda qo'yib Run qiling:
   `supabase/migrations/0001_mvp.sql`, `0002_service_role_grants.sql`,
   `0003_authenticated_grants.sql`, `0004_full_schema.sql`.
3. Project Settings -> API dan `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` ni oling.
4. Sinov uchun `supabase/seed_test.sql` ni SQL Editor da Run qiling (test markaz, guruh, o'quvchi `M7-0001`, karta `A1B2C3D4`, qurilma kaliti `test-device-key`).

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

### 5. Flutter ilova (Android + veb)

Noutbukda bir marta:

1. Flutter SDK ni o'rnating: https://docs.flutter.dev/get-started/install/windows
   - ZIP ni yuklab, masalan `C:\flutter` ga chiqaring.
   - `C:\flutter\bin` ni Path ga qo'shing.
   - PowerShell ni qayta ochib: `flutter --version` va `flutter doctor`.
   - Veb uchun Chrome kerak (o'rnatilgan). Android uchun Android Studio kerak.
2. `app\` ichida platforma papkalarini yarating:
   `cd app` -> `flutter create . --platforms=android,web --project-name meta7_app --org com.meta7`
3. `Copy-Item .env.example .env` qilib, `app\.env` ga `SUPABASE_ANON_KEY` ni yozing
   (Supabase -> Project Settings -> API -> anon / publishable key). Bu fayl git ga tushmaydi.
4. `flutter pub get`
5. Ishga tushirish:
   - Veb (Chrome): `.\run.ps1`
   - Android (ulangan telefon/emulyator): `.\run.ps1 -Device android`

Muhim: Supabase -> Authentication -> Providers -> Email da "Confirm email" ni o'chirsangiz, ro'yxatdan o'tgach darhol kirasiz. Yoqilgan bo'lsa, ilova "Emailga havola yuborildi" deb aytadi.

Birinchi ro'yxatdan o'tgan hisob avtomatik `owner` (ega) bo'ladi va ilova markaz nomini so'raydi. Keyingi hisoblar `student` (o'quvchi) bo'lib yaratiladi; rol va markazni SQL Editor orqali ega belgilaydi:
`update public.profiles set role = 'admin', center_id = '<markaz uuid>' where full_name = '<ism>';`

### 6. Ilovani internetga joylashtirish (telefonda ochish uchun)

1. Noutbukda `app\` ichida: `.\build_web.ps1`
   Natija: `app\build\web` papkasi (sayt fayllari).
2. Brauzerda https://app.netlify.com/drop ni oching va bepul hisob bilan kiring.
3. `app\build\web` papkasini o'sha sahifaga drag-and-drop qiling.
4. Netlify havola beradi, masalan `https://meta7-xxxx.netlify.app`.
5. Supabase -> Authentication -> URL Configuration -> Site URL ga shu havolani yozib Save qiling.
   Shunda email tasdiqlash havolasi shu saytga qaytaradi.

Telefonda: havolani oching (iPhone: Safari, Android: Chrome).
iPhone'da Share -> Add to Home Screen qilsa, ilova kabi ishlaydi.

Kod o'zgarganda: `.\build_web.ps1` ni qayta ishga tushirib, Netlify'da `build\web` ni
"Deploys -> Drag and drop" orqali yana yuklang. Foydalanuvchilar saytni yangilaganda
yangi versiyani oladi (Android ilova Play Market orqali yangilanadi).

### 6.1. Mavsumiy va tadbir dizayni

Butun ko'rinish `app/lib/theme.dart` faylida boshqariladi. Hozir `Qish` mavzusi yoqilgan.
Mavzular: `winter`, `spring`, `summer`, `autumn` va `event` (tadbir uchun).
Almashtirish uchun `AppThemes.current` qatorini o'zgartiring, masalan:

```dart
static const SeasonTheme current = AppThemes.spring;
```

Yangi mavzu qo'shish: `AppThemes` ichida yangi `SeasonTheme` yozib, `current` ga qo'ying.
Ekranlar va komponentlar avtomatik yangi rang va fonni oladi.
Qayta yuklash uchun `.\build_web.ps1` va Netlify Drop.

Eslatma: saytga faqat `SUPABASE_ANON_KEY` tushadi (u ommaviy kalit, bazani RLS himoya qiladi).
`SUPABASE_SERVICE_ROLE_KEY` ilovaga hech qachon qo'yilmaydi.

### 7. Keyingi qadamlar

- Noutbukda `0004_full_schema.sql` ni Supabase SQL Editor da Run qilish, keyin ilovani qayta ishga tushirib sinash.
- 2-bosqich ekranlari: dars jadvali, baholar, rag'bat/jarima, ticket, onlayn darslar, AI yordamchi.
- AI yordamchi (Gemini) va o'qituvchi bilan chat.
- Oxirida: to'liq sinov va Netlify'ga joylashtirish.
