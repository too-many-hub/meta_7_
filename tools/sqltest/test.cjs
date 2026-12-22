// SQL migratsiyani lokal Postgres (PGlite) da sinash.
// Ishga tushirish: cd tools/sqltest && node test.cjs
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { PGlite } = require('@electric-sql/pglite');

const MIGRATIONS_DIR = path.join(__dirname, '..', '..', 'supabase', 'migrations');

let passed = 0;
let failed = 0;
function check(name, cond, extra) {
  if (cond) {
    passed++;
    console.log('  PASS  ' + name);
  } else {
    failed++;
    console.log('  FAIL  ' + name + (extra !== undefined ? '  => ' + JSON.stringify(extra) : ''));
  }
}

const uid = () => crypto.randomUUID();

(async () => {
  const db = await PGlite.create();

  // Supabase muhitini taqlid qilish
  await db.exec(`
    create schema if not exists auth;
    create table auth.users (
      id uuid primary key default gen_random_uuid(),
      email text,
      phone text,
      raw_user_meta_data jsonb default '{}'::jsonb
    );
    create or replace function auth.uid() returns uuid language sql stable as $$
      select nullif(current_setting('app.uid', true), '')::uuid
    $$;
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin;
    grant usage on schema public, auth to anon, authenticated;
    grant execute on function auth.uid() to anon, authenticated;
  `);

  // Barcha migratsiyalar tartib bo'yicha: 0001, 0002, 0003, 0004 ...
  const migrations = fs.readdirSync(MIGRATIONS_DIR).filter((f) => f.endsWith('.sql')).sort();
  for (const file of migrations) {
    await db.exec(fs.readFileSync(path.join(MIGRATIONS_DIR, file), 'utf8'));
  }
  console.log('Migratsiyalar:', migrations.join(', '));

  // Supabase dagi kabi jadval huquqlari
  await db.exec(`
    grant select, insert, update, delete on all tables in schema public to anon, authenticated;
    grant usage, select on all sequences in schema public to anon, authenticated;
    grant execute on all functions in schema public to anon, authenticated;
  `);

  async function qAs(uidValue, role, sql, params = []) {
    await db.query("select set_config('app.uid', $1, false)", [uidValue || '']);
    await db.exec(`set role ${role}`);
    try {
      return await db.query(sql, params);
    } finally {
      await db.exec('reset role');
      await db.query("select set_config('app.uid', '', false)");
    }
  }

  const owner = uid(), admin1 = uid(), teacher1 = uid(), stuA = uid(), stuB = uid(), admin2 = uid(), stuC = uid();
  const mkUser = (id, name) =>
    db.query('insert into auth.users (id, email, raw_user_meta_data) values ($1, $2, $3::jsonb)', [
      id,
      name.toLowerCase().replace(/\s+/g, '.') + '@test.local',
      JSON.stringify({ full_name: name }),
    ]);

  console.log('\n[1] Foydalanuvchi yaratish va rollar');
  await mkUser(owner, 'Owner Test');
  check('birinchi foydalanuvchi = owner', (await db.query('select role from profiles where id=$1', [owner])).rows[0].role === 'owner');
  for (const [id, name] of [[admin1, 'Admin Bir'], [teacher1, 'Teacher Bir'], [stuA, 'Ali Valiyev'], [stuB, 'Bek Valiyev'], [admin2, 'Admin Ikki'], [stuC, 'Chet Oquvchi']]) {
    await mkUser(id, name);
  }
  check('keyingi foydalanuvchi = student', (await db.query('select role from profiles where id=$1', [admin1])).rows[0].role === 'student');
  await db.query("update profiles set role='admin' where id in ($1,$2)", [admin1, admin2]);
  await db.query("update profiles set role='teacher' where id=$1", [teacher1]);

  console.log('\n[2] Owner markaz yaratadi');
  const c1 = (await qAs(owner, 'authenticated', "select public.create_center('Meta 7 Chilonzor', 'Toshkent') as id")).rows[0].id;
  check('markaz yaratildi', !!c1);
  check('owner center_id biriktirildi', (await db.query('select center_id from profiles where id=$1', [owner])).rows[0].center_id === c1);
  let err = null;
  try { await qAs(admin1, 'authenticated', "select public.create_center('Ruxsatsiz', null)"); } catch (e) { err = e.message; }
  check('admin markaz yarata olmaydi', !!err && /NOT_OWNER/.test(err), err);

  const c2 = uid();
  await db.query("insert into centers(id,name) values ($1,'Boshqa markaz')", [c2]);
  await db.query('update profiles set center_id=$1 where id in ($2,$3)', [c2, admin2, stuC]);
  await db.query('update profiles set center_id=$1 where id in ($2,$3,$4,$5)', [c1, admin1, teacher1, stuA, stuB]);

  console.log("\n[3] Admin o'z markazida guruh, o'quvchi, e'lon yaratadi");
  const g1 = (await qAs(admin1, 'authenticated', "insert into groups(center_id,name,teacher_id,room) values ($1,'Matematika-1',$2,'101') returning id", [c1, teacher1])).rows[0].id;
  const sA = (await qAs(admin1, 'authenticated', "insert into students(center_id,profile_id,full_name,student_code,nfc_uid) values ($1,$2,'Ali Valiyev','M7-0001','A1B2C3D4') returning id", [c1, stuA])).rows[0].id;
  const sB = (await qAs(admin1, 'authenticated', "insert into students(center_id,full_name,student_code,nfc_uid) values ($1,'Bek Valiyev','M7-0002','B2C3D4E5') returning id", [c1])).rows[0].id;
  await qAs(admin1, 'authenticated', 'insert into group_students(group_id,student_id) values ($1,$2),($1,$3)', [g1, sA, sB]);
  const eventId = (await qAs(admin1, 'authenticated', "insert into events(center_id,title,body,created_by) values ($1,'Ota-onalar yig''ilishi','Shanba 10:00',$2) returning id", [c1, admin1])).rows[0].id;
  check('guruh yaratildi', !!g1);
  check("o'quvchilar yaratildi", !!sA && !!sB);
  check("e'lon yaratildi", !!eventId);
  err = null;
  try {
    await qAs(admin2, 'authenticated', "insert into groups(center_id,name) values ($1,'Begona guruh')", [c1]);
  } catch (e) { err = e.message; }
  check("admin boshqa markazga guruh qo'sha olmaydi", !!err && /row-level security/i.test(err), err);

  console.log('\n[4] Qurilma va NFC davomat');
  const d1 = (await qAs(admin1, 'authenticated', "select public.create_device($1,'Turniket 1','Kirish','secret-key-1') as id", [c1])).rows[0].id;
  check('qurilma yaratildi', !!d1);
  check('qurilma kaliti hash bilan saqlandi', (await db.query('select key_hash from devices where id=$1', [d1])).rows[0].key_hash !== 'secret-key-1');
  err = null;
  try { await qAs(admin2, 'authenticated', "select public.create_device($1,'Begona','Xona','k')", [c1]); } catch (e) { err = e.message; }
  check('admin boshqa markazga qurilma qo\'sha olmaydi', !!err && /WRONG_CENTER/.test(err), err);

  const scan = async (key, card) => (await qAs(null, 'anon', 'select public.nfc_scan($1,$2) as r', [key, card])).rows[0].r;

  let r = await scan('secret-key-1', 'a1b2c3d4');
  check('1-tegish = kirish (in), kichik harfli UID ham qabul qilinadi', r.status === 'ok' && r.kind === 'in' && r.full_name === 'Ali Valiyev' && r.group === 'Matematika-1', r);
  r = await scan('secret-key-1', 'A1B2C3D4');
  check("5 sekund ichida takroriy tegish e'tiborsiz qoldiriladi", r.status === 'ignored' && r.message === 'too_fast', r);
  r = await scan('notogri-kalit', 'A1B2C3D4');
  check("noto'g'ri qurilma kaliti rad etiladi", r.status === 'error' && r.message === 'invalid_device', r);
  r = await scan('secret-key-1', 'DEADBEEF');
  check("noma'lum karta rad etiladi", r.status === 'error' && r.message === 'unknown_card', r);

  await db.query("update attendance set scanned_at = now() - interval '20 seconds' where id = (select id from attendance where student_id=$1 order by scanned_at desc limit 1)", [sA]);
  r = await scan('secret-key-1', 'A1B2C3D4');
  check('2-tegish = chiqish (out)', r.status === 'ok' && r.kind === 'out', r);
  await db.query("update attendance set scanned_at = now() - interval '20 seconds' where id = (select id from attendance where student_id=$1 order by scanned_at desc limit 1)", [sA]);
  r = await scan('secret-key-1', 'A1B2C3D4');
  check("3-tegish yana kirish (in)", r.status === 'ok' && r.kind === 'in', r);

  const att = (await db.query('select kind, notified, center_id from attendance where student_id=$1 order by scanned_at', [sA])).rows;
  check('davomatda 3 ta yozuv bor', att.length === 3, att);
  check("barcha yozuvlar notified=false (bot hali yubormagan)", att.every((a) => a.notified === false));
  check("davomat markazi to'g'ri", att.every((a) => a.center_id === c1));
  check('qurilma last_seen_at yangilandi', (await db.query('select last_seen_at from devices where id=$1', [d1])).rows[0].last_seen_at !== null);

  console.log("\n[5] Qurilmaga bog'lash (1 qurilma = 1 hisob)");
  const bind = async (who, fp) => (await qAs(who, 'authenticated', 'select public.bind_device($1) as r', [fp])).rows[0].r;
  const unbind = async (who, fp) => (await qAs(who, 'authenticated', 'select public.unbind_device($1) as r', [fp])).rows[0].r;
  check("birinchi bog'lash ok", (await bind(stuA, 'fp-ali-1')).status === 'ok');
  check("o'sha hisob qayta bog'laydi", (await bind(stuA, 'fp-ali-1')).status === 'ok');
  r = await bind(stuB, 'fp-ali-1');
  check('boshqa hisob shu qurilmadan kirolmaydi', r.status === 'error' && r.message === 'device_taken', r);
  r = await bind(stuA, 'fp-ali-2');
  check("bir hisob ikkinchi qurilma ololmaydi", r.status === 'error' && r.message === 'user_has_other_device', r);
  check('o\'qituvchi o\'z qurilmasini bog\'laydi', (await bind(teacher1, 'fp-teacher')).status === 'ok');
  check("boshqa markaz admini bo'shata olmaydi", (await unbind(admin2, 'fp-ali-1')).status === 'not_found');
  check("owner bo'shatadi", (await unbind(owner, 'fp-ali-1')).status === 'ok');
  check("bo'shagach boshqa hisob bog'laydi", (await bind(stuB, 'fp-ali-1')).status === 'ok');
  check("eski hisob boshqa qurilmaga o'ta olmaydi", (await bind(stuA, 'fp-ali-9')).status === 'ok');

  console.log('\n[6] RLS: kim nimani ko\'radi');
  const rowsStuA = (await qAs(stuA, 'authenticated', 'select id from students')).rows;
  check("o'quvchi faqat o'zini ko'radi", rowsStuA.length === 1 && rowsStuA[0].id === sA, rowsStuA);
  check('profilga bog\'lanmagan o\'quvchi hech kimni ko\'rmaydi', (await qAs(stuB, 'authenticated', 'select id from students')).rows.length === 0);
  check("o'quvchi qurilmalarni ko'rmaydi", (await qAs(stuA, 'authenticated', 'select id from devices')).rows.length === 0);
  const profRows = (await qAs(stuA, 'authenticated', 'select id from profiles')).rows;
  check(
    "o'quvchi o'z profili va o'z o'qituvchisini ko'radi (boshqalarni emas)",
    profRows.length === 2 && profRows.some((x) => x.id === stuA) && profRows.some((x) => x.id === teacher1),
    profRows
  );
  check("o'quvchi o'z davomatini ko'radi", (await qAs(stuA, 'authenticated', 'select id from attendance')).rows.length === 3);
  check("boshqa o'quvchi davomatni ko'rmaydi", (await qAs(stuB, 'authenticated', 'select id from attendance')).rows.length === 0);
  check("admin o'z markazi o'quvchilarini ko'radi", (await qAs(admin1, 'authenticated', 'select id from students')).rows.length === 2);
  check("admin boshqa markaz o'quvchilarini ko'rmaydi", (await qAs(admin2, 'authenticated', 'select id from students')).rows.length === 0);
  check("o'qituvchi o'z markazi o'quvchilarini ko'radi", (await qAs(teacher1, 'authenticated', 'select id from students')).rows.length === 2);
  check("admin o'z guruhini ko'radi", (await qAs(admin1, 'authenticated', 'select id from groups')).rows.length === 1);
  check("boshqa admin guruhni ko'rmaydi", (await qAs(admin2, 'authenticated', 'select id from groups')).rows.length === 0);
  await qAs(stuA, 'authenticated', "update students set full_name='Buzildi' where id=$1", [sA]);
  check("o'quvchi o'z yozuvini o'zgartira olmaydi", (await db.query('select full_name from students where id=$1', [sA])).rows[0].full_name === 'Ali Valiyev');
  await qAs(admin2, 'authenticated', "update students set full_name='Buzildi' where id=$1", [sA]);
  check("boshqa markaz admini o'quvchini o'zgartira olmaydi", (await db.query('select full_name from students where id=$1', [sA])).rows[0].full_name === 'Ali Valiyev');
  await qAs(admin1, 'authenticated', "update students set full_name='Ali Valiyev' where id=$1", [sA]);

  console.log('\n[7] Rolni himoya qilish va profil');
  err = null;
  try { await qAs(admin1, 'authenticated', "update profiles set role='owner' where id=$1", [admin1]); } catch (e) { err = e.message; }
  check("admin o'z rolini owner qilolmaydi", !!err && /NOT_ALLOWED/.test(err), err);
  err = null;
  try { await qAs(admin1, 'authenticated', 'update profiles set is_active=false where id=$1', [owner]); } catch (e) { err = e.message; }
  check('admin ownerni bloklay olmaydi', !!err && /NOT_ALLOWED/.test(err), err);
  await qAs(admin1, 'authenticated', "update profiles set full_name='Admin Yangi' where id=$1", [admin1]);
  check("admin o'z ismini o'zgartira oladi", (await db.query('select full_name from profiles where id=$1', [admin1])).rows[0].full_name === 'Admin Yangi');
  await qAs(stuA, 'authenticated', "select public.update_my_profile('Ali Valiyev', '+998901112233')");
  check("o'quvchi o'z telefonini yangilaydi", (await db.query('select phone from profiles where id=$1', [stuA])).rows[0].phone === '+998901112233');

  console.log("\n[8] O'qituvchi filtri: faqat o'z guruhi va o'quvchilari");
  const g2 = (await qAs(admin1, 'authenticated', "insert into groups(center_id,name,room) values ($1,'Fizika-1','202') returning id", [c1])).rows[0].id;
  const sD = (await qAs(admin1, 'authenticated', "insert into students(center_id,full_name,student_code,nfc_uid) values ($1,'Dilnoza Karimova','M7-0004','D4E5F6A7') returning id", [c1])).rows[0].id;
  await qAs(admin1, 'authenticated', 'insert into group_students(group_id,student_id) values ($1,$2)', [g2, sD]);
  r = await scan('secret-key-1', 'D4E5F6A7');
  check("boshqa guruh o'quvchisi kirdi", r.status === 'ok' && r.kind === 'in' && r.full_name === 'Dilnoza Karimova', r);

  const tGroups = (await qAs(teacher1, 'authenticated', 'select id from groups')).rows;
  check("o'qituvchi faqat o'z guruhini ko'radi", tGroups.length === 1 && tGroups[0].id === g1, tGroups);
  const tStu = (await qAs(teacher1, 'authenticated', 'select id from students')).rows;
  check("o'qituvchi faqat o'z guruhlari o'quvchilarini ko'radi", tStu.length === 2 && tStu.every((x) => x.id !== sD), tStu);
  const tAtt = (await qAs(teacher1, 'authenticated', 'select id from attendance')).rows;
  check("o'qituvchi faqat o'z o'quvchilari davomatini ko'radi", tAtt.length === 3, tAtt);
  check("admin markazning hamma davomatini ko'radi", (await qAs(admin1, 'authenticated', 'select id from attendance')).rows.length === 4);
  check("o'quvchi faqat o'z guruhini ko'radi", (await qAs(stuA, 'authenticated', 'select id from groups')).rows.length === 1);

  console.log('\n[9] Sessiyalar (kirish/chiqish juftligi)');
  const sesA = (await db.query('select check_out, duration_minutes from sessions where student_id=$1 order by check_in', [sA])).rows;
  check("o'quvchi uchun 2 ta sessiya: biri yopilgan, biri ochiq", sesA.length === 2 && sesA[0].check_out !== null && sesA[0].duration_minutes >= 0 && sesA[1].check_out === null, sesA);
  check("yangi o'quvchi uchun ochiq sessiya bor", (await db.query('select count(*)::int as n from sessions where student_id=$1 and check_out is null', [sD])).rows[0].n === 1);
  check("o'quvchi o'z sessiyasini ko'radi", (await qAs(stuA, 'authenticated', 'select id from sessions')).rows.length === 2);
  check("boshqa o'quvchi sessiyani ko'rmaydi", (await qAs(stuB, 'authenticated', 'select id from sessions')).rows.length === 0);

  console.log("\n[10] Yangi jadvallar: jadval, baho, rag'bat, ticket, onlayn dars, AI, audit");
  const schId = (await qAs(admin1, 'authenticated', "insert into schedule(center_id,group_id,day_of_week,start_time,end_time) values ($1,$2,1,'09:00','10:30') returning id", [c1, g1])).rows[0].id;
  check('jadval yaratildi', !!schId);
  err = null;
  try { await qAs(teacher1, 'authenticated', "insert into schedule(center_id,group_id,day_of_week,start_time,end_time) values ($1,$2,2,'09:00','10:30')", [c1, g1]); } catch (e) { err = e.message; }
  check("o'qituvchi jadvalni o'zgartira olmaydi", !!err && /row-level security/i.test(err), err);
  check("o'qituvchi o'z guruhi jadvalini ko'radi", (await qAs(teacher1, 'authenticated', 'select id from schedule')).rows.length === 1);
  check("o'quvchi o'z guruhi jadvalini ko'radi", (await qAs(stuA, 'authenticated', 'select id from schedule')).rows.length === 1);
  check("boshqa markaz admini jadvalni ko'rmaydi", (await qAs(admin2, 'authenticated', 'select id from schedule')).rows.length === 0);

  const gradeId = (await qAs(admin1, 'authenticated', "insert into grades(center_id,student_id,group_id,teacher_id,subject,score) values ($1,$2,$3,$4,'Matematika',85) returning id", [c1, sA, g1, teacher1])).rows[0].id;
  check("baho qo'yildi", !!gradeId);
  check("o'quvchi o'z bahosini ko'radi", (await qAs(stuA, 'authenticated', 'select id from grades')).rows.length === 1);
  check("boshqa o'quvchi bahoni ko'rmaydi", (await qAs(stuB, 'authenticated', 'select id from grades')).rows.length === 0);
  check("o'qituvchi o'z o'quvchisi bahosini ko'radi", (await qAs(teacher1, 'authenticated', 'select id from grades')).rows.length === 1);
  check("boshqa markaz admini bahoni ko'rmaydi", (await qAs(admin2, 'authenticated', 'select id from grades')).rows.length === 0);
  const gT = (await qAs(teacher1, 'authenticated', "insert into grades(center_id,student_id,group_id,teacher_id,subject,score) values ($1,$2,$3,$4,'Matematika',90) returning id", [c1, sA, g1, teacher1])).rows[0].id;
  check("o'qituvchi o'z o'quvchisiga baho qo'yadi", !!gT);
  err = null;
  try { await qAs(teacher1, 'authenticated', "insert into grades(center_id,student_id,subject,score) values ($1,$2,'Fizika',50)", [c1, sD]); } catch (e) { err = e.message; }
  check("o'qituvchi boshqa guruh o'quvchisiga baho qo'ya olmaydi", !!err && /row-level security/i.test(err), err);

  await qAs(admin1, 'authenticated', "insert into rewards_fines(center_id,student_id,kind,title,amount,reason,created_by) values ($1,$2,'reward','Eng tez o''quvchi',5000,'Tezlik',$3)", [c1, sA, admin1]);
  check("o'quvchi o'z rag'batini ko'radi", (await qAs(stuA, 'authenticated', 'select id from rewards_fines')).rows.length === 1);
  check("boshqa markaz rag'batni ko'rmaydi", (await qAs(admin2, 'authenticated', 'select id from rewards_fines')).rows.length === 0);
  err = null;
  try { await qAs(stuA, 'authenticated', "insert into rewards_fines(center_id,student_id,kind,title) values ($1,$2,'reward','O''zimga')", [c1, sA]); } catch (e) { err = e.message; }
  check("o'quvchi o'ziga rag'bat yozolmaydi", !!err && /row-level security/i.test(err), err);

  const tkId = (await qAs(stuA, 'authenticated', "insert into tickets(center_id,student_id,group_id,subject,body) values ($1,$2,$3,'Savol','Uy vazifasi tushunarsiz') returning id", [c1, sA, g1])).rows[0].id;
  check("o'quvchi ticket yaratadi", !!tkId);
  check("o'quvchi o'z ticketini ko'radi", (await qAs(stuA, 'authenticated', 'select id from tickets')).rows.length === 1);
  check("boshqa o'quvchi ticketni ko'rmaydi", (await qAs(stuB, 'authenticated', 'select id from tickets')).rows.length === 0);
  check("o'qituvchi o'z o'quvchisi ticketini ko'radi", (await qAs(teacher1, 'authenticated', 'select id from tickets')).rows.length === 1);
  await qAs(teacher1, 'authenticated', "update tickets set answer='Daftar 5-bet', status='answered', answered_by=$2, answered_at=now() where id=$1", [tkId, teacher1]);
  check("o'qituvchi ticketga javob beradi", (await db.query('select status from tickets where id=$1', [tkId])).rows[0].status === 'answered');
  err = null;
  try { await qAs(stuA, 'authenticated', "insert into tickets(center_id,student_id,subject,body) values ($1,$2,'Boshqa','x')", [c1, sD]); } catch (e) { err = e.message; }
  check("o'quvchi boshqa o'quvchi nomidan ticket yozolmaydi", !!err && /row-level security/i.test(err), err);

  await qAs(teacher1, 'authenticated', "insert into online_lessons(center_id,group_id,title,link,created_by) values ($1,$2,'Onlayn dars','https://meet.example/abc',$3)", [c1, g1, teacher1]);
  check("o'qituvchi o'z guruhiga onlayn dars qo'shadi", (await qAs(teacher1, 'authenticated', 'select id from online_lessons')).rows.length === 1);
  check("o'quvchi o'z guruhi onlayn darsini ko'radi", (await qAs(stuA, 'authenticated', 'select id from online_lessons')).rows.length === 1);
  err = null;
  try { await qAs(teacher1, 'authenticated', "insert into online_lessons(center_id,group_id,title,link) values ($1,$2,'Boshqa','https://x')", [c1, g2]); } catch (e) { err = e.message; }
  check("o'qituvchi boshqa guruhga onlayn dars qo'sha olmaydi", !!err && /row-level security/i.test(err), err);

  const chatId = (await qAs(stuA, 'authenticated', "insert into ai_chats(center_id,student_id,title) values ($1,$2,'Yordam') returning id", [c1, sA])).rows[0].id;
  check("o'quvchi AI chat yaratadi", !!chatId);
  await qAs(stuA, 'authenticated', "insert into ai_messages(chat_id,role,content) values ($1,'user','Salom')", [chatId]);
  check("o'quvchi o'z AI xabarini ko'radi", (await qAs(stuA, 'authenticated', 'select id from ai_messages')).rows.length === 1);
  check("boshqa o'quvchi AI chatni ko'rmaydi", (await qAs(stuB, 'authenticated', 'select id from ai_chats')).rows.length === 0);
  check("admin markaz AI chatini ko'radi", (await qAs(admin1, 'authenticated', 'select id from ai_chats')).rows.length === 1);
  check("boshqa markaz admini AI chatni ko'rmaydi", (await qAs(admin2, 'authenticated', 'select id from ai_chats')).rows.length === 0);

  await db.query("insert into audit_log(center_id,actor_id,action,entity_type,entity_id,details) values ($1,$2,'test','attendance','1','{}'::jsonb)", [c1, admin1]);
  check("admin o'z markazi audit logini ko'radi", (await qAs(admin1, 'authenticated', 'select id from audit_log')).rows.length === 1);
  check("o'quvchi audit logni ko'rmaydi", (await qAs(stuA, 'authenticated', 'select id from audit_log')).rows.length === 0);
  check("boshqa markaz admini audit logni ko'rmaydi", (await qAs(admin2, 'authenticated', 'select id from audit_log')).rows.length === 0);
  err = null;
  try { await qAs(admin1, 'authenticated', "insert into audit_log(center_id,actor_id,action) values ($1,$2,'fake')", [c1, admin1]); } catch (e) { err = e.message; }
  check("authenticated audit_log ga yoza olmaydi", !!err && /row-level security/i.test(err), err);

  console.log('\n[11] 3-bosqich: vazifa, chat, ariza, noma\'lum karta, AI (profil bo\'yicha)');
  const hwId = (await qAs(teacher1, 'authenticated', "insert into homework(center_id,group_id,teacher_id,title,description,due_date) values ($1,$2,$3,'1-mashq','Kitob 12-bet','2026-12-25') returning id", [c1, g1, teacher1])).rows[0].id;
  check("o'qituvchi o'z guruhiga uy vazifasi beradi", !!hwId);
  err = null;
  try { await qAs(teacher1, 'authenticated', "insert into homework(center_id,group_id,teacher_id,title) values ($1,$2,$3,'Boshqa guruh')", [c1, g2, teacher1]); } catch (e) { err = e.message; }
  check("o'qituvchi boshqa guruhga vazifa bera olmaydi", !!err && /row-level security/i.test(err), err);
  check("o'quvchi o'z guruhi vazifasini ko'radi", (await qAs(stuA, 'authenticated', 'select id from homework')).rows.length === 1);
  check("boshqa o'quvchi vazifani ko'rmaydi", (await qAs(stuB, 'authenticated', 'select id from homework')).rows.length === 0);
  const subId = (await qAs(stuA, 'authenticated', "insert into homework_submissions(homework_id,student_id,content,status) values ($1,$2,'Javobim','checked') returning id", [hwId, sA])).rows[0].id;
  check("o'quvchi vazifa javobini yuboradi", !!subId);
  check("o'quvchi holatni 'checked' qilib qo'ya olmaydi", (await db.query('select status from homework_submissions where id=$1', [subId])).rows[0].status === 'submitted');
  await qAs(stuA, 'authenticated', "update homework_submissions set content='Tuzatilgan javob', status='checked' where id=$1", [subId]);
  const subRow = (await db.query('select content, status from homework_submissions where id=$1', [subId])).rows[0];
  check("o'quvchi javobini tahrirlaydi, holat o'zgarmaydi", subRow.content === 'Tuzatilgan javob' && subRow.status === 'submitted', subRow);
  err = null;
  try { await qAs(stuB, 'authenticated', "insert into homework_submissions(homework_id,student_id,content) values ($1,$2,'Boshqa nomidan')", [hwId, sA]); } catch (e) { err = e.message; }
  check("o'quvchi boshqa o'quvchi nomidan javob yubora olmaydi", !!err && /row-level security/i.test(err), err);
  check("o'qituvchi o'z o'quvchisi javobini ko'radi", (await qAs(teacher1, 'authenticated', 'select id from homework_submissions')).rows.length === 1);
  await qAs(teacher1, 'authenticated', "update homework_submissions set status='checked', teacher_comment='Yaxshi', checked_by=$2, checked_at=now() where id=$1", [subId, teacher1]);
  check("o'qituvchi javobni tekshirildi deb belgilaydi", (await db.query('select status from homework_submissions where id=$1', [subId])).rows[0].status === 'checked');

  const msgId = (await qAs(stuA, 'authenticated', "insert into messages(center_id,sender_id,receiver_id,body) values ($1,$2,$3,'Ustoz, savolim bor') returning id", [c1, stuA, teacher1])).rows[0].id;
  check("o'quvchi o'qituvchisiga xabar yozadi", !!msgId);
  check("o'qituvchi xabarni ko'radi", (await qAs(teacher1, 'authenticated', 'select id from messages')).rows.length === 1);
  check("boshqa o'quvchi chatni ko'rmaydi", (await qAs(stuB, 'authenticated', 'select id from messages')).rows.length === 0);
  err = null;
  try { await qAs(stuC, 'authenticated', "insert into messages(center_id,sender_id,receiver_id,body) values ($1,$2,$3,'Chet markazdan')", [c1, stuC, teacher1]); } catch (e) { err = e.message; }
  check("boshqa markaz o'quvchisi o'qituvchiga yozolmaydi", !!err && /row-level security/i.test(err), err);
  err = null;
  try { await qAs(stuA, 'authenticated', "insert into messages(center_id,sender_id,receiver_id,body) values ($1,$2,$3,'O''zgartirib')", [c1, teacher1, stuA]); } catch (e) { err = e.message; }
  check("boshqa nomidan xabar yozib bo'lmaydi", !!err && /row-level security/i.test(err), err);

  check("mehmon markazlar ro'yxatini ko'radi", (await qAs(null, 'anon', 'select id from list_public_centers()')).rows.length >= 2);
  const appId = (await qAs(null, 'anon', "select submit_application($1,'Ota-ona Ism','+998901112233','Bola Ism',2015,'Matematika') as id", [c1])).rows[0].id;
  check("mehmon ariza qoldiradi", !!appId);
  check("mehmon arizalarni ko'ra olmaydi", (await qAs(null, 'anon', 'select id from applications')).rows.length === 0);
  check("admin o'z markazi arizasini ko'radi", (await qAs(admin1, 'authenticated', 'select id from applications')).rows.length === 1);
  check("boshqa markaz admini arizani ko'rmaydi", (await qAs(admin2, 'authenticated', 'select id from applications')).rows.length === 0);
  await qAs(admin1, 'authenticated', "update applications set status='accepted', handled_by=$2, handled_at=now() where id=$1", [appId, admin1]);
  check("admin arizani qabul qiladi", (await db.query('select status from applications where id=$1', [appId])).rows[0].status === 'accepted');

  const unknownScan = await db.query("select nfc_scan('secret-key-1','CAFEBABE') as r");
  check("noma'lum karta unknown_scans ga yoziladi", unknownScan.rows[0].r.message === 'unknown_card');
  check("admin noma'lum kartani ko'radi", (await qAs(admin1, 'authenticated', 'select uid from unknown_scans')).rows.some((x) => x.uid === 'CAFEBABE'));

  const myAi = (await qAs(teacher1, 'authenticated', "insert into ai_chats(center_id,profile_id,title) values ($1,$2,'AI') returning id", [c1, teacher1])).rows[0].id;
  check("o'qituvchi AI chat yaratadi", !!myAi);
  await qAs(teacher1, 'authenticated', "insert into ai_messages(chat_id,role,content) values ($1,'user','Savol')", [myAi]);
  check("o'qituvchi o'z AI xabarini ko'radi", (await qAs(teacher1, 'authenticated', 'select id from ai_messages')).rows.length === 1);
  err = null;
  try { await qAs(stuA, 'authenticated', "insert into ai_messages(chat_id,role,content) values ($1,'user','Boshqa')", [myAi]); } catch (e) { err = e.message; }
  check("o'quvchi boshqa AI chatiga yozolmaydi", !!err && /row-level security/i.test(err), err);

  console.log('\n[12] Davomat yozuvini bekor qilish');
  const attS = (await db.query('select id from attendance where student_id=$1 order by scanned_at', [sA])).rows;
  const firstAtt = attS[0].id;
  let vres = (await qAs(teacher1, 'authenticated', 'select public.void_attendance($1,$2) as r', [firstAtt, ''])).rows[0].r;
  check("sababsiz bekor qilib bo'lmaydi", vres.status === 'error' && vres.message === 'reason_required', vres);
  vres = (await qAs(stuA, 'authenticated', 'select public.void_attendance($1,$2) as r', [firstAtt, 'Xato'])).rows[0].r;
  check("o'quvchi yozuvni bekor qila olmaydi", vres.status === 'error' && vres.message === 'not_allowed', vres);
  vres = (await qAs(admin2, 'authenticated', 'select public.void_attendance($1,$2) as r', [firstAtt, 'Xato'])).rows[0].r;
  check("boshqa markaz admini bekor qila olmaydi", vres.status === 'error' && vres.message === 'not_allowed', vres);
  vres = (await qAs(teacher1, 'authenticated', 'select public.void_attendance($1,$2) as r', [firstAtt, "Breloq boshqa o'quvchida edi"])).rows[0].r;
  check("o'qituvchi o'z o'quvchisi yozuvini bekor qiladi", vres.status === 'ok', vres);
  const vRow = (await db.query('select voided_at, voided_by, void_reason, void_notified from attendance where id=$1', [firstAtt])).rows[0];
  check("yozuv o'chmaydi, sabab va holat saqlanadi", vRow.voided_at !== null && vRow.voided_by === teacher1 && vRow.void_reason === "Breloq boshqa o'quvchida edi" && vRow.void_notified === false, vRow);
  vres = (await qAs(teacher1, 'authenticated', 'select public.void_attendance($1,$2) as r', [firstAtt, 'Yana'])).rows[0].r;
  check("takroran bekor qilib bo'lmaydi", vres.status === 'error' && vres.message === 'already_voided', vres);
  check("o'quvchi bekor qilingan yozuvni tarixda ko'radi", (await qAs(stuA, 'authenticated', 'select id, voided_at from attendance')).rows.some((x) => x.id === firstAtt && x.voided_at !== null));
  for (const a of attS.slice(1)) {
    await qAs(admin1, 'authenticated', 'select public.void_attendance($1,$2) as r', [a.id, 'Xato tekkizish']);
  }
  check("hammasi bekor qilinsa sessiyalar tozalanadi", (await db.query('select count(*)::int as n from sessions where student_id=$1', [sA])).rows[0].n === 0);
  await db.query("update attendance set scanned_at = now() - interval '10 seconds' where student_id=$1", [sA]);
  r = await scan('secret-key-1', 'A1B2C3D4');
  check("bekor qilingan yozuvlardan keyin tekkizish yana kirish (in)", r.status === 'ok' && r.kind === 'in', r);
  check("yangi kirish uchun sessiya ochildi", (await db.query('select count(*)::int as n from sessions where student_id=$1 and check_out is null', [sA])).rows[0].n === 1);

  console.log(`\nNatija: ${passed} PASS, ${failed} FAIL`);
  await db.close();
  process.exit(failed ? 1 : 0);
})().catch((e) => {
  console.error('TEST XATOSI:', e);
  process.exit(1);
});
