// SQL migratsiyani lokal Postgres (PGlite) da sinash.
// Ishga tushirish: cd tools/sqltest && node test.cjs
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { PGlite } = require('@electric-sql/pglite');

const MIGRATION = path.join(__dirname, '..', '..', 'supabase', 'migrations', '0001_mvp.sql');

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
    grant usage on schema public, auth to anon, authenticated;
    grant execute on function auth.uid() to anon, authenticated;
  `);

  await db.exec(fs.readFileSync(MIGRATION, 'utf8'));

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
  check("o'quvchi faqat o'z profilini ko'radi", profRows.length === 1 && profRows[0].id === stuA, profRows);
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

  console.log(`\nNatija: ${passed} PASS, ${failed} FAIL`);
  await db.close();
  process.exit(failed ? 1 : 0);
})().catch((e) => {
  console.error('TEST XATOSI:', e);
  process.exit(1);
});
