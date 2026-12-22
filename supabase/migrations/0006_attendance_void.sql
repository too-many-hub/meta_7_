-- Davomat yozuvini bekor qilish (masalan: breloq boshqa o'quvchida bo'lgan yoki xato tekkizilgan).
-- Yozuv o'chirilmaydi: voided_at, voided_by, void_reason saqlanadi.
-- Sessiyalar (kirish/chiqish juftliklari) faqat bekor qilinmagan yozuvlardan qayta hisoblanadi.
-- Bot void_notified = false yozuvlar uchun ota-onaga tuzatish xabarini yuboradi.
-- 0005 dan keyin SQL Editor da bir marta Run qiling.

alter table public.attendance
  add column if not exists voided_at timestamptz,
  add column if not exists voided_by uuid references public.profiles(id) on delete set null,
  add column if not exists void_reason text,
  add column if not exists void_notified boolean not null default true;

create index if not exists attendance_void_unnotified_idx
  on public.attendance (voided_at)
  where voided_at is not null and void_notified = false;

-- O'quvchining sessiyalarini faqat bekor qilinmagan davomat yozuvlaridan qayta quradi.
create or replace function public.rebuild_sessions(p_student_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  r record;
begin
  delete from public.sessions where student_id = p_student_id;
  for r in
    select * from public.attendance
     where student_id = p_student_id and voided_at is null
     order by scanned_at asc, id asc
  loop
    if r.kind = 'in' then
      update public.sessions
         set check_out = r.scanned_at,
             duration_minutes = greatest(0, floor(extract(epoch from (r.scanned_at - check_in)) / 60)::int)
       where student_id = p_student_id and check_out is null and check_in <= r.scanned_at;
      insert into public.sessions (center_id, student_id, check_in)
      values (r.center_id, p_student_id, r.scanned_at);
    else
      update public.sessions
         set check_out = r.scanned_at,
             duration_minutes = greatest(0, floor(extract(epoch from (r.scanned_at - check_in)) / 60)::int)
       where id = (
         select id from public.sessions
          where student_id = p_student_id and check_out is null and check_in <= r.scanned_at
          order by check_in desc limit 1
       );
    end if;
  end loop;
end $$;

-- Faqat void_attendance ichidan chaqiriladi.
revoke all on function public.rebuild_sessions(uuid) from public, anon, authenticated;

-- Davomat yozuvini bekor qiladi.
-- Huquq: owner; admin (o'z markazi); o'qituvchi (o'z guruhi o'quvchisi).
create or replace function public.void_attendance(p_attendance_id bigint, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_att public.attendance%rowtype;
  v_role public.user_role;
  v_center uuid;
begin
  if auth.uid() is null then
    return jsonb_build_object('status', 'error', 'message', 'not_authenticated');
  end if;
  if p_reason is null or length(trim(p_reason)) < 3 then
    return jsonb_build_object('status', 'error', 'message', 'reason_required');
  end if;

  select * into v_att from public.attendance where id = p_attendance_id for update;
  if not found then
    return jsonb_build_object('status', 'error', 'message', 'not_found');
  end if;

  v_role := public.my_role();
  v_center := public.my_center();

  if not (
    v_role = 'owner'
    or (v_role = 'admin' and v_att.center_id = v_center)
    or (v_role = 'teacher' and v_att.center_id = v_center and public.teacher_has_student(v_att.student_id))
  ) then
    return jsonb_build_object('status', 'error', 'message', 'not_allowed');
  end if;

  if v_att.voided_at is not null then
    return jsonb_build_object('status', 'error', 'message', 'already_voided');
  end if;

  update public.attendance
     set voided_at = now(),
         voided_by = auth.uid(),
         void_reason = trim(p_reason),
         void_notified = false
   where id = p_attendance_id;

  perform public.rebuild_sessions(v_att.student_id);

  return jsonb_build_object('status', 'ok');
end $$;

grant execute on function public.void_attendance(bigint, text) to authenticated;

-- nfc_scan: bekor qilingan yozuvlar keyingi kirish/chiqishni belgilashda hisobga olinmaydi.
create or replace function public.nfc_scan(p_device_key text, p_uid text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_dev public.devices%rowtype;
  v_stu public.students%rowtype;
  v_last public.attendance%rowtype;
  v_kind public.attendance_kind;
  v_group text;
  v_now timestamptz := now();
begin
  if p_device_key is null or p_uid is null or length(trim(p_uid)) = 0 then
    return jsonb_build_object('status', 'error', 'message', 'missing_params');
  end if;

  select * into v_dev from public.devices
   where key_hash = public.hash_key(p_device_key) and is_active
   limit 1;
  if not found then
    return jsonb_build_object('status', 'error', 'message', 'invalid_device');
  end if;

  update public.devices set last_seen_at = v_now where id = v_dev.id;

  select * into v_stu from public.students
   where upper(trim(nfc_uid)) = upper(trim(p_uid)) and is_active and center_id = v_dev.center_id
   limit 1;
  if not found then
    insert into public.unknown_scans (center_id, device_id, uid, scanned_at)
    values (v_dev.center_id, v_dev.id, upper(trim(p_uid)), v_now);
    return jsonb_build_object('status', 'error', 'message', 'unknown_card');
  end if;

  select * into v_last from public.attendance
   where student_id = v_stu.id and voided_at is null
   order by scanned_at desc limit 1;

  if found and v_last.scanned_at > v_now - interval '5 seconds' then
    return jsonb_build_object('status', 'ignored', 'message', 'too_fast');
  end if;

  v_kind := case when v_last.kind = 'in' then 'out'::public.attendance_kind else 'in'::public.attendance_kind end;

  insert into public.attendance (center_id, student_id, device_id, nfc_uid, kind, scanned_at)
  values (v_stu.center_id, v_stu.id, v_dev.id, v_stu.nfc_uid, v_kind, v_now);

  select g.name into v_group
    from public.group_students gs join public.groups g on g.id = gs.group_id
   where gs.student_id = v_stu.id
   order by g.name limit 1;

  return jsonb_build_object(
    'status', 'ok',
    'kind', v_kind,
    'student_id', v_stu.id,
    'full_name', v_stu.full_name,
    'group', coalesce(v_group, ''),
    'scanned_at', v_now
  );
end $$;
