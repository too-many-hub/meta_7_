-- Sinov ma'lumotlari (faqat test uchun). Supabase SQL Editor da bir marta Run qiling.
-- Markaz: Meta 7 Test markazi, guruh: Matematika-1, o'quvchi: Ali Valiyev (M7-0001),
-- NFC karta UID: A1B2C3D4, turniket kaliti: test-device-key

insert into public.centers (id, name, address)
values ('11111111-1111-1111-1111-111111111111', 'Meta 7 Test markazi', 'Toshkent')
on conflict (id) do update set name = excluded.name, address = excluded.address;

insert into public.groups (center_id, name, room)
values ('11111111-1111-1111-1111-111111111111', 'Matematika-1', '101')
on conflict (center_id, name) do nothing;

insert into public.students (center_id, full_name, student_code, nfc_uid, parent_name, parent_phone)
values ('11111111-1111-1111-1111-111111111111', 'Ali Valiyev', 'M7-0001', 'A1B2C3D4', 'Vali aka', '+998901112233')
on conflict (center_id, student_code) do update
set full_name = excluded.full_name,
    nfc_uid = excluded.nfc_uid,
    parent_name = excluded.parent_name,
    parent_phone = excluded.parent_phone,
    is_active = true;

insert into public.group_students (group_id, student_id)
select g.id, s.id
from public.groups g
join public.students s on s.center_id = g.center_id and s.student_code = 'M7-0001'
where g.center_id = '11111111-1111-1111-1111-111111111111'
  and g.name = 'Matematika-1'
on conflict do nothing;

insert into public.devices (center_id, name, location, key_hash)
values ('11111111-1111-1111-1111-111111111111', 'Turniket 1', 'Kirish', public.hash_key('test-device-key'))
on conflict (key_hash) do update set is_active = true, name = excluded.name;

insert into public.events (center_id, title, body)
select '11111111-1111-1111-1111-111111111111', 'Ota-onalar yig''ilishi', 'Shanba kuni soat 10:00 da'
where not exists (
  select 1 from public.events
  where center_id = '11111111-1111-1111-1111-111111111111' and title = 'Ota-onalar yig''ilishi'
);

-- Natijani ko'rish
select s.full_name, s.student_code, s.nfc_uid, g.name as group_name, d.name as device
from public.students s
left join public.group_students gs on gs.student_id = s.id
left join public.groups g on g.id = gs.group_id
left join public.devices d on d.center_id = s.center_id and d.key_hash = public.hash_key('test-device-key')
where s.center_id = '11111111-1111-1111-1111-111111111111' and s.student_code = 'M7-0001';
