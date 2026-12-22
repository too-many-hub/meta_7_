# meta_7_ — o'quv markazi davomat va boshqaruv tizimi

O'quv markazi uchun tizim: NFC orqali davomat, ota-onaga Telegram xabari, baza va boshqaruv paneli.

## Hozirgi holat (MVP)

| Qism | Papka | Holat |
|---|---|---|
| Baza: jadvallar, funksiyalar, xavfsizlik (RLS) | `supabase/migrations/0001_mvp.sql` | Yozildi, lokal Postgres'da 48/48 test o'tdi. Supabase'da hali ishga tushirilmagan |
| Telegram bot (ota-ona + xodim hisoboti) | `bot/` | Yozildi, soxta (mock) muhitda 46/46 test o'tdi. Haqiqiy Telegram/Supabase bilan sinalgan (ota-ona xabari, bekor qilish) |
| ESP32 + RC522 NFC | `esp32/meta7_nfc/` | Yozildi, kompilyatsiya qilinmagan |
| Flutter ilova (veb + Android) | `app/` | Ro'yxatdan o'tish, kirish, qurilmaga bog'lash, rol bo'yicha bosh ekran. Ega/direktor: boshqaruv paneli (jonli davomat), o'quvchi (yangi breloq kartasini tanlash), guruh, qurilma, e'lon, arizalar. O'qituvchi/o'quvchi: uy vazifalari, maxfiy chat, AI yordamchi. 6 ta tanlanadigan ko'rinish (Yangi yil, Qish, Bahor, Yoz, Kuz, Tadbir) |
| 2-bosqich poydevori | `supabase/migrations/0004_full_schema.sql` | Jadval, sessiya, baho, rag'bat/jarima, ticket, onlayn dars, AI chat, audit log jadvallari va RLS; o'qituvchi filtri; realtime |
| 3-bosqich: vazifa, chat, ariza, noma'lum karta, AI | `supabase/migrations/0005_features.sql` | Uy vazifasi va javoblar, o'qituvchi-o'quvchi maxfiy chati, arizalar, `unknown_scans`, o'qituvchi/ega AI chati. 117/117 SQL test o'tdi. Supabase'da hali ishga tushirilmagan |
| Davomatni bekor qilish | `supabase/migrations/0006_attendance_void.sql` | Qo'lda bekor qilish (sabab bilan), sessiyalarni qayta qurish, ota-onaga tuzatish xabari |
| Yuz bilan tasdiqlash + 7:00–9:00 hisoboti | `supabase/migrations/0007_face_verification.sql` | Yuz rasmi, `pending` yozuv, 2 daqiqada avtomatik bekor qilish, hisobot chatini ulash. 157/157 SQL test o'tdi |
| AI yordamchi (Gemini) | `supabase/functions/ai-chat/index.ts` | Kod tayyor. Supabase Edge Function sifatida joylashtirish va `GEMINI_API_KEY` secret kerak (6.2-bo'lim) |

To'liq reja: [docs/REJA.md](docs/REJA.md).

## Papka tuzilishi

```
app/                      Flutter ilova (Android + veb)
  lib/main.dart           kirish nuqtasi, AuthGate (kirgan/kirmagan bo'yicha ekran)
  lib/config.dart         SUPABASE_URL va SUPABASE_ANON_KEY (--dart-define orqali)
  lib/device.dart         1 qurilma = 1 hisob (qurilma raqami + bind_device)
  lib/errors.dart         xato xabarlari o'zbekcha
  lib/format.dart         vaqt va rol nomlari
  lib/theme.dart          mavzular (yangi yil, qish, bahor, yoz, kuz, tadbir) va fon
  lib/support.dart        yordam: telefon, email, Telegram, ish vaqti
  lib/widgets/            umumiy kichik vidjetlar (menyu ramkasi, davomat qatori, xato/qayta urinish)
  lib/screens/            login, register, home (menyu), dashboard, students, groups, devices, events,
                          applications, application_form, homework, chat, ai, theme, support
  run.ps1                 ilovani app\.env dagi kalitlar bilan ishga tushirish
  .env.example            namuna (app\.env git ga tushmaydi)
bot/                      Telegram bot (Python, aiogram)
  config.py               sozlamalarni muhitdan / bot/.env dan o'qish
  db.py                   Supabase REST mijoz
  handlers.py             /start, /boglash, /farzandlarim, /davomat, /elonlar, /sozlamalar
  notifications.py        "notified=false" davomatni topib ota-onaga xabar yuborish, eski pending yozuvlarni bekor qilish
  report.py               har kuni 07:00–09:00 kelganlar hisobotini ega/direktor chatiga yuborish
  main.py                 kirish nuqtasi
docs/REJA.md              mahsulot rejasi
esp32/meta7_nfc/          ESP32 + RC522 kodi (Arduino IDE)
supabase/migrations/      SQL migratsiyalar
supabase/functions/ai-chat/  AI yordamchi Edge Function (Google Gemini)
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
   `0003_authenticated_grants.sql`, `0004_full_schema.sql`, `0005_features.sql`,
   `0006_attendance_void.sql`, `0007_face_verification.sql`.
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
Xodimlar uchun: `/ulash KOD` (hisobot chatini ulash), `/hisobot` (bugungi 7:00–9:00 ro'yxatini hozir ko'rish).
AI xulosa uchun `bot/.env` ga `SUPABASE_ANON_KEY` ni ham qo'shing (ixtiyoriy; bo'lmasa ro'yxat AI xulosasiz yuboriladi).
Hisobot vaqti kerak bo'lsa `REPORT_HOUR` (standart 9) va `REPORT_MINUTE` (standart 5) bilan o'zgartiriladi.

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

### 6.1. Ko'rinishlar (mavzular)

Barcha ko'rinish `app/lib/theme.dart` faylida boshqariladi. Foydalanuvchi ilovaning
yuqori o'ng burchagidagi palitra tugmasidan o'zi yoqtirgan ko'rinishni tanlaydi.
Tanlov qurilmada eslab qolinadi.

Mavzular: `newyear` (Yangi yil — standart), `winter` (Qish), `spring` (Bahor),
`summer` (Yoz), `autumn` (Kuz), `event` (Tadbir).

"Qish" mavzusida qor jonli yog'adi, yuqori chetda to'planadi va bo'lim
almashganda supurilgandek pastga surilib tushadi (`SeasonBackground`, `AppShell`).

Yangi mavzu qo'shish: `AppThemes` ichida yangi `SeasonTheme` yozing va `all` ro'yxatiga
qo'shing. Ekranlar va komponentlar avtomatik yangi rang va fonni oladi.
Qayta yuklash uchun `.\build_web.ps1` va Netlify Drop.

Eslatma: saytga faqat `SUPABASE_ANON_KEY` tushadi (u ommaviy kalit, bazani RLS himoya qiladi).
`SUPABASE_SERVICE_ROLE_KEY` ilovaga hech qachon qo'yilmaydi.

### 6.2. AI yordamchi (Gemini + OpenAI zaxira) ni ulash

Asosiy: **Google Gemini** (`gemini-2.5-flash`). U ishlamasa (kalit yo'q, limit tugadi,
xato), funksiya avtomatik **OpenAI** ga o'tadi (`gpt-4o-mini`). Kalitlar ilovaga
tushmaydi — faqat Supabase serverida saqlanadi.

1. Kalit oling: https://aistudio.google.com/apikey (Gemini) va/yoki
   https://platform.openai.com/api-keys (OpenAI). Kamida bittasi kerak.
2. Supabase Dashboard -> Edge Functions -> Create a new function -> nomi `ai-chat`
   -> kodni `supabase/functions/ai-chat/index.ts` dan qo'ying -> Deploy.
   (Yoki noutbukda Supabase CLI: `supabase functions deploy ai-chat`.)
3. Edge Functions -> Secrets -> `GEMINI_API_KEY` = Gemini kaliti va/yoki
   `OPENAI_API_KEY` = OpenAI kaliti. Ixtiyoriy: `GEMINI_MODEL`, `OPENAI_MODEL`.
4. Ilovani qayta yuklang. O'quvchi/o'qituvchi "AI" bo'limida, ega/direktor
   yuqoridagi robot tugmasidan sinaydi.

Kalitni chatga, faylga yoki git ga yozmang. Faqat Supabase secretida saqlang.
Agar kalit chatda yuborilgan bo'lsa, uni bekor qilib, yangisini yarating.

### 6.3. NFC davomat qanday ishlaydi (real tartib)

1. **Breloq**: NTAG213 / MIFARE (13.56 MGts) plastik breloq. Uning UID raqami zavodda
yozilgan va o'zgarmaydi. Shuning uchun ilova breloqqa ID yozmaydi, balki UID ni
o'quvchiga biriktiradi.
2. **Qurilma**: ESP32 + RC522 o'quvchi (`esp32/meta7_nfc/`). U breloq UID sini Wi-Fi orqali
`nfc_scan` funksiyasiga yuboradi (anon key + qurilma kaliti bilan).
3. **Baza**: UID o'quvchiga biriktirilgan bo'lsa, 1-tegish = `in`, 2-tegish = `out`.
`attendance` ga yoziladi, `sessions` ga kirish/chiqish vaqti tushadi.
4. **Bot**: `notified=false` yozuvni olib ota-onaga Telegram xabar yuboradi (bot ishlab turishi kerak).
5. **Yangi breloqni biriktirish**: direktor "O'quvchilar" -> o'quvchi -> "Breloq UID"
maydonida yangi breloqni turniketda 1 marta o'qitadi. Ilovada oxirgi 30 daqiqada
o'qilgan "Yangi karta: UID" tugmasi chiqadi — uni bosib Saqlash kifoya. Yoki UID ni
qo'lda yozish mumkin.
6. **Breloq yo'qolsa**: shu o'quvchiga boshqa breloqning UID ini biriktirish (eskisi almashtiriladi).

### 6.4. Ariza va aloqa

- Kirish sahifasida "Ariza qoldirish" tugmasi bor: mehmon markazni tanlab ariza qoldiradi.
Direktor "Arizalar" bo'limida ko'rib qabul qiladi yoki rad etadi.
- "Yordam va aloqa" sahifasidagi telefon, email, Telegram, ish vaqti
`app/lib/support.dart` faylida o'zgartiriladi.

### 6.5. Xodimlar (direktor / o'qituvchi) qo'shish

Ilovada "Xodimlar" bo'limi bor (ega va direktor ko'radi).

- **Ega (owner)**: direktor va o'qituvchi qo'shadi, parolni yangilaydi, o'chiradi.
- **Direktor (admin)**: faqat o'z markaziga o'qituvchi qo'shadi va ularni boshqaradi.

Hisob Supabase Edge Function `admin-users` orqali yaratiladi (`service_role` kaliti
faqat serverda ishlatiladi, ilovaga qo'yilmaydi).

1. Supabase Dashboard -> Edge Functions -> Create a new function -> nomi `admin-users`
   -> kodni `supabase/functions/admin-users/index.ts` dan qo'ying -> Deploy.
2. Alohida secret kerak emas (`SUPABASE_URL`, `SUPABASE_ANON_KEY`,
   `SUPABASE_SERVICE_ROLE_KEY` avtomatik mavjud).
3. Ilovada "Xodimlar" -> "Xodim qo'shish": F.I.Sh, email, parol va lavozim.
   Xodim shu email va parol bilan kiradi. Email tasdiqlash shart emas.
4. Yangi xodim kirmasdan turib, direktor "Guruhlar" da unga guruh biriktiradi.

### 6.6. Yuz bilan tasdiqlash va 7:00–9:00 hisoboti

1. Supabase SQL Editor da `0007_face_verification.sql` ni Run qiling. `student-faces` nomli yopiq
   Storage bucket va uning xavfsizlik qoidalari avtomatik yaratiladi.
2. Botni qayta ishga tushiring. AI xulosa uchun `bot/.env` ga `SUPABASE_ANON_KEY` ni qo'shing.
   `ai-chat` Edge Function ni yangilang (hisobot rejimi qo'shildi).
3. Ilovada `O'quvchilar` -> o'quvchi -> `Yuz rasmi` -> rasm tanlang yoki kameradan oling -> `Saqlash`.
   Rasm bo'lmasa, o'sha o'quvchining NFC yozuvi 2 daqiqadan keyin bekor qilinadi.
4. Eshik oldidagi planshetda ega yoki direktor hisobi bilan kiring:
   `Boshqa` -> `Yuz bilan tasdiqlash`. Birinchi ochilishda yuz modeli yuklanadi (internet kerak),
   keyin kamera ishlaydi. Ekran ochiq turishi kerak.
5. Hisobotni ulash: `Boshqa` -> `Davomat` -> `7:00–9:00 hisoboti` kartasini bosing.
   6 xonali kod chiqadi. Botni ochib `/ulash KOD` yuboring. Kod 15 daqiqa amal qiladi.
   Har kuni 09:05 da 07:00–09:00 orasida kelganlar (F.I.Sh, guruh, kelgan vaqt) shu chatga yuboriladi.
6. Ishlash tartibi: NFC tegish -> yozuv `pending` -> planshet kamerasi yuzni tekshiradi va
   ko'zingizni yumib-ochishni so'raydi -> mos kelsa `verified`, sessiya ochiladi, ota-onaga xabar ketadi.
   Yuz 3 marta mos kelmasa yoki 2 daqiqa o'tib ketsa yozuv avtomatik bekor qilinadi. Bunday yozuv
   ota-onaga yuborilmagani uchun tuzatish xabari ham yuborilmaydi.
7. Kamera ishlamasa yoki rasm yo'q bo'lsa, planshet ekranidagi `Xodim ko'rib tasdiqladi (zaxira)`
   tugmasi bilan xodim qo'lda tasdiqlashi mumkin. Xato yozuvni `Davomat` bo'limida ⛔ bilan bekor qilish ham qoladi.

Eslatma: Android ilovani yig'ishda `face_detection_tflite` uchun CMake kerak bo'ladi. Android Studio ->
SDK Manager -> SDK Tools da `CMake` ni o'rnating. Veb brauzerda yuzni tekshirish ishlamaydi (faqat Android planshet).

### 7. Keyingi qadamlar

- Supabase SQL Editor da `0006_attendance_void.sql` va `0007_face_verification.sql` ni Run qiling,
  keyin botni va ilovani qayta ishga tushiring.
- `ai-chat` va `admin-users` Edge Function larini joylashtirib, `GEMINI_API_KEY`/
  `OPENAI_API_KEY` secretlarini qo'ying (6.2, 6.5). Hisobotdagi AI xulosa uchun `ai-chat` ni yangilang.
- `app/lib/support.dart` dagi aloqa ma'lumotlarini haqiqiy telefon/email bilan almashtiring.
- Qolgan 2-bosqich ekranlari: dars jadvali, baholar, rag'bat/jarima, ticket, onlayn darslar.
- Bot testini tugatib, Netlify'ga joylashtirish.
