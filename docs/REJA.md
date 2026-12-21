# meta_7_ — To'liq reja

Xususiy maktablar va o'quv markazlari uchun davomat va boshqaruv tizimi.
Android ilova + kompyuter uchun sayt bir xil bazada ishlaydi.

Texnologiyalar: Flutter (Android va Web), Supabase (baza, kirish, fayl saqlash, real vaqt),
Telegram bot (Python, aiogram), Gemini API (AI yordamchi).

---

## 1. Rollar va huquqlar

| Rol | Kim | Nima qiladi |
|---|---|---|
| Owner | Markaz egasi | Hamma narsa: filialalar, adminlar, umumiy hisobot, tarif, sozlamalar |
| Admin | Direktor / bo'lim boshlig'i | O'z bo'limi: o'quvchi, o'qituvchi, guruh, jadval, davomat, rag'bat, jarima |
| O'qituvchi | Foydalanuvchi | O'z guruhlari, davomatni ko'rish, baho/o'zlashtirish, o'quvchi bilan chat, onlayn dars |
| O'quvchi | Foydalanuvchi | O'z jadvali, davomati, o'zlashtirishi, AI yordamchi, o'qituvchiga savol |
| Ota-ona | Telegram bot | Farzandi haqida xabar oladi (bot ichida) |

Har bir rol uchun alohida interfeys. Kirish Supabase Auth orqali (telefon yoki email + parol).

## 2. Ekranlar

### Owner
- Boshqaruv paneli: o'quvchilar soni, bugungi davomat, to'lovlar, faol guruhlar
- Filiallar ro'yxati: qo'shish, tahrirlash, o'chirish
- Adminlar: yaratish, bo'limga tayinlash, bloklash
- Xodimlar, barcha guruhlar, umumiy jadval
- Moliyaviy hisobot, reyting (eng yaxshi o'quvchi/o'qituvchi)
- Sozlamalar: markaz profili, ish vaqti, bildirishnoma matnlari
- Qurilmalar ro'yxati: kim qaysi qurilmada kirgan

### Admin
- O'quvchilar: ro'yxatga olish, tahrirlash, guruhga qo'shish, o'chirish/arxivlash
- O'qituvchilar: ro'yxatga olish, guruh biriktirish
- Guruhlar: yaratish, o'qituvchi va xona biriktirish
- Dars jadvali: haftalik jadval, o'zgartirish
- Davomat: real vaqtda kirish/chiqish, qo'lda tuzatish
- Rag'bat va jarima: sabab, izoh
- Tadbirlar va e'lonlar (botga yuboriladi)
- O'zlashtirish: baholar, reyting

### O'qituvchi
- Bugungi darslar va guruhlarim
- Davomat (real vaqt)
- O'quvchilarga baho va izoh qo'yish
- O'quvchi bilan yakka chat; savolga javob berish
- Onlayn dars yaratish (havola bilan)

### O'quvchi
- Bosh sahifa: keyingi dars, davomat holati, reyting
- Jadval
- O'zlashtirish va rag'bat/jarima
- AI yordamchi (savol-javob), o'qituvchiga uzatish (ticket)
- Onlayn darslar
- E'lonlar
- Profil, NFC ID (brelok raqami)

## 3. Ma'lumotlar bazasi (asosiy jadvallar)

- `centers` — markazlar (filial, nom, manzil, ish vaqti)
- `profiles` — foydalanuvchilar (auth bilan bog'lanadi, rol, ism, telefon)
- `students` — o'quvchi profili (guruh, NFC UID, ota-ona bot akkaunti)
- `teachers` — o'qituvchi profili
- `groups` — guruhlar (nom, o'qituvchi, admin, xona)
- `group_students` — o'quvchi va guruh bog'lanishi
- `schedule` — dars jadvali (guruh, kun, boshlanish, tugash, xona)
- `attendance` — har bir tegish: o'quvchi, qurilma, NFC UID, vaqt, tur (`in` / `out`)
- `sessions` — kunlik kirish/chiqish juftligi (darsda qatnashgan vaqt)
- `grades` — o'zlashtirish baholari
- `rewards_fines` — rag'bat va jarimalar
- `events` — e'lon va tadbirlar
- `devices` — qurilmalar (turniket, ID, admin, holat, oxirgi aloqa)
- `device_bindings` — qurilma ↔ foydalanuvchi (1 qurilma = 1 hisob)
- `parent_links` — ota-ona Telegram akkaunti ↔ o'quvchi
- `ai_chats`, `ai_messages` — AI suhbatlari
- `tickets` — o'quvchi savollari o'qituvchiga
- `online_lessons` — onlayn dars havolalari
- `audit_log` — muhim o'zgarishlar tarixi

Supabase RLS (qator darajasidagi xavfsizlik) har bir rol uchun sozlanadi: Owner hammasini, Admin faqat o'z markazi/bo'limini, foydalanuvchi faqat o'zini ko'radi.

## 4. NFC davomat oqimi

1. O'quvchi turniketga brelokni tekizadi.
2. Qurilma NFC UID va qurilma ID sini API ga yuboradi (HTTPS + maxsus kalit).
3. Server UID ni `students` yoki `teachers` bilan solishtiradi.
4. Oldingi holat `in` bo'lsa — bu safar `out`, aks holda `in`.
5. `attendance` ga yoziladi, real vaqtda admin/o'qituvchi ekranida ko'rinadi.
6. Telegram bot ota-onaga darhol xabar yuboradi:
   - "Ali 08:02 da markazga kirdi (Matematika guruhi)"
   - "Ali 10:05 da chiqdi. Bugun: 2 soat 3 daqiqa."
7. Kechikish, kelmagan yoki ruxsatsiz vaqt bo'lsa — ogohlantirish.
8. Qo'lda tuzatish mumkin, lekin `audit_log` ga yoziladi.

Qurilma uchun alohida API endpoint: `POST /functions/v1/nfc-scan` (kalit bilan).
Qurilma internetga ulanishi va HTTPS so'rov yuborishi kerak. Aniq usul qurilma modeliga qarab belgilanadi.

## 5. Qurilmaga bog'lash (1 qurilma = 1 ID)

- Ilova birinchi kirishda qurilma ID sini oladi (qurilmaning doimiy raqami).
- `device_bindings` ga yoziladi: qurilma ID ↔ foydalanuvchi ID.
- Boshqa hisob shu qurilmadan kirmoqchi bo'lsa — rad etiladi: "Bu qurilma boshqa hisobga bog'langan".
- Qurilmani faqat Owner yoki Admin "bo'shatadi" (masalan, telefon almashtirilsa).
- Ilova orqali ma'lumot o'zgartirish faqat tasdiqlangan qurilmada mumkin.
- Shubhali urinishlar `audit_log` ga yoziladi.

## 6. Telegram bot

- Ota-ona `/start` bosadi → farzand ismi, familiyasi, guruhi va biriktirilgan ID ni kiritadi.
- ID `students` bilan mos kelsa — bog'lanadi. Mos kelmasa — "ID topilmadi, markazga murojaat qiling".
- Bir ota-ona bir nechta farzandni bog'lashi mumkin.
- Bot yuboradigan xabarlar:
  - kirish/chiqish, kunlik yig'indi
  - darsga kelmaganlik, kechikish
  - baho va o'zlashtirish o'zgarishi
  - rag'bat/jarima
  - markaz e'lonlari va tadbirlar
  - jadval o'zgarishi
- Buyruqlar: `/farzandlarim`, `/davomat`, `/jadval`, `/elonlar`, `/sozlamalar` (bildirishnomani o'chirish).
- Bot Supabase bilan bir xil bazada ishlaydi (bot yozadigan jadval: `parent_links`, `bot_notifications`).
- Mavjud botni qayta tuzamiz, eski foydalanuvchilar va guruhlarni saqlab qolamiz (agar kod bo'lsa).

## 7. AI yordamchi (Gemini API)

- Ilova ichida chat. O'quvchi savol yozadi.
- AI konteksti: o'quvchi guruhi, jadvali, oxirgi mavzular, markaz qoidalari.
- Markaz hujjatlari (qoidalar, dastur, FAQ) yuklanadi — AI shulardan javob beradi.
- AI ishonchi past bo'lsa yoki o'quvchi so'rasa — o'qituvchiga `ticket` yuboriladi.
- O'qituvchi javob beradi, o'quvchi ilovada ko'radi, xohlasa bot orqali xabar oladi.
- Barcha AI suhbatlari `ai_chats` da saqlanadi (ota-ona/admin ko'rishi mumkin).
- Gemini API kaliti faqat serverda (Supabase Edge Function) saqlanadi, ilovada emas.

## 8. Kompyuter sayti

- Flutter Web: bir xil kod bazasi. Owner va Admin uchun katta ekranga moslashgan jadval (table) ko'rinishlari.
- Sayt va ilova bir bazada — o'zgarish darhol ikkisida ko'rinadi.
- Saytda ham xuddi shu 3 rol uchun interfeys.

## 9. Bosqichlar

### 1-bosqich — MVP
1. Supabase loyihasi, baza jadvallari, RLS qoidalari
2. Ro'yxatdan o'tish va 3 rol
3. Quranilma: markaz, guruh, o'quvchi, o'qituvchi qo'shish
4. NFC API endpoint va davomat yozish logikasi
5. Telegram bot: ota-ona bog'lash va kirish/chiqish xabarlari
6. Flutter ilova skeleti (Android + Web): login, davomat ro'yxati

### 2-bosqich — To'liq funksiya
1. Dars jadvali, o'zlashtirish, rag'bat/jarima
2. Qurilmaga bog'lash (1 qurilma = 1 hisob)
3. AI yordamchi (Gemini) va o'qituvchiga ticket
4. Onlayn darslar va chat
5. E'lonlar, hisobotlar, reyting

### 3-bosqich — Chiqarish
1. Ilovani sinash, xatolarni tuzatish
2. Play Market: akkaunt, ilova tavsifi, ekran rasmlari, maxfiylik siyosati, imzolangan AAB
3. Saytni domen va hostingga chiqarish

## 10. Play Market uchun kerak bo'ladi

- Google Play Console akkaunti (bir martalik to'lov)
- Ilova ikonkasi va nomi: meta_7_
- Qisqa va to'liq tavsif (o'zbek, rus, ingliz)
- 3–8 ta ekran rasmi
- Maxfiylik siyosati sahifasi (saytda joylashadi)
- Imzolangan AAB fayl (imzo kaliti xavfsiz saqlanadi)
- Ma'lumot xavfsizligi formasi (qanday ma'lumot yig'ilishi)
- Kontent reytingi so'rovnomasi

## 11. Hozir kerak bo'lgan ma'lumotlar

1. NFC qurilma modeli va ma'lumot yuborish usuli (qo'llanma yoki API hujjati bo'lsa yuklang).
2. Mavjud Telegram bot kodi (bo'lsa yuklang yoki GitHub havolasini bering).
3. Gemini API kaliti — keyin Freebuff Sozlamalari → Secrets ga `GEMINI_API_KEY` nomi bilan saqlanadi.
4. Supabase loyihasi — keyin ochamiz, kalitlar Secrets ga saqlanadi.
