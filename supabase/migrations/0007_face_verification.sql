-- meta_7_ 4-bosqich: yuz bilan shaxsni tasdiqlash, avtomatik bekor qilish va 7:00-9:00 hisoboti.
-- 0006 dan keyin SQL Editor da bir marta Run qiling.
--
-- Oqim:
--   1) NFC tegish -> nfc_scan -> attendance yozuvi "pending" (yoki rasm yo'q bo'lsa "no_photo") bo'lib turadi.
--      Sessiya va ota-ona xabari faqat yuz tasdiqlangandan keyin yaratiladi.
--   2) Planshet (Ilova -> Boshqa -> Yuz bilan tasdiqlash) kamerada yuzni tekshiradi va verify_attendance ni chaqiradi.
--   3) 2 daqiqa ichida tasdiqlanmasa yoki 3 marta mos kelmasa yozuv avtomatik bekor qilinadi.
--      Bunday yozuv ota-onaga yuborilmagani uchun tuzatish xabari ham yuborilmaydi (void_notified = true).
--   4) Ega/direktor botda /ulash KOD orqali hisobot chatini ulaydi. Bot har kuni 09:05 da 07:00-09:00 kelganlar
--      ro'yxatini yuboradi.

-- ---------- Yuz rasmi va tekshirish maydonlari ----------

alter table public.students
  add column if not exists face_photo_path text;

alter table public.attendance
  add column if not exists verification_status text not null default 'verified',
  add column if not exists verified_at timestamptz,
  add column if not exists verified_by uuid references public.profiles(id) on delete set null,
  add column if not exists verification_score numeric(6,4),
  add column if not exists verification_attempts int not null default 0,
  add column if not exists verify_deadline timestamptz;

do $$ begin
  alter table public.attendance add constraint attendance_verification_status_check
    check (verification_status in ('verified', 'pending', 'no_photo', 'failed'));
exception when duplicate_object then null; end $$;

create index if not exists attendance_pending_idx
  on public.attendance (center_id, verify_deadline)
  where voided_at is null and verification_status in ('pending', 'no_photo');

-- ---------- Sessiya faqat tasdiqlangan yozuvdan yaratiladi ----------

create or replace function public.sessions_on_attendance() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.verification_status <> 'verified' then
    return new;
  end if;

  if new.kind = 'in' then
    update public.sessions
       set check_out = new.scanned_at,
           duration_minutes = greatest(0, floor(extract(epoch from (new.scanned_at - check_in)) / 60)::int)
     where student_id = new.student_id and check_out is null and check_in <= new.scanned_at;
    insert into public.sessions (center_id, student_id, check_in)
    values (new.center_id, new.student_id, new.scanned_at);
  else
    update public.sessions
       set check_out = new.scanned_at,
           duration_minutes = greatest(0, floor(extract(epoch from (new.scanned_at - check_in)) / 60)::int)
     where id = (
       select id from public.sessions
        where student_id = new.student_id and check_out is null and check_in <= new.scanned_at
        order by check_in desc limit 1
     );
  end if;
  return new;
end $$;

-- ---------- nfc_scan: yozuvni tekshirishga qo'yadi ----------

create or replace function public.nfc_scan(p_device_key text, p_uid text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_dev public.devices%rowtype;
  v_stu public.students%rowtype;
  v_last public.attendance%rowtype;
  v_pending public.attendance%rowtype;
  v_kind public.attendance_kind;
  v_group text;
  v_status text;
  v_has_photo boolean;
  v_id bigint;
  v_now timestamptz := now();
  v_deadline timestamptz := v_now + interval '120 seconds';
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

  -- Shu o'quvchi uchun tasdiqlanmagan yozuv turgan bo'lsa, yangisini yaratmaymiz.
  select * into v_pending from public.attendance
   where student_id = v_stu.id
     and voided_at is null
     and verification_status in ('pending', 'no_photo')
     and verify_deadline > v_now
   order by scanned_at desc limit 1;
  if found then
    return jsonb_build_object('status', 'ignored', 'message', 'verification_pending');
  end if;

  select * into v_last from public.attendance
   where student_id = v_stu.id and voided_at is null and verification_status = 'verified'
   order by scanned_at desc limit 1;

  if found and v_last.scanned_at > v_now - interval '5 seconds' then
    return jsonb_build_object('status', 'ignored', 'message', 'too_fast');
  end if;

  v_kind := case when v_last.kind = 'in' then 'out'::public.attendance_kind else 'in'::public.attendance_kind end;
  v_has_photo := v_stu.face_photo_path is not null and length(trim(v_stu.face_photo_path)) > 0;
  v_status := case when v_has_photo then 'pending' else 'no_photo' end;

  insert into public.attendance
    (center_id, student_id, device_id, nfc_uid, kind, scanned_at, notified,
     verification_status, verify_deadline)
  values
    (v_stu.center_id, v_stu.id, v_dev.id, v_stu.nfc_uid, v_kind, v_now, false,
     v_status, v_deadline)
  returning id into v_id;

  select g.name into v_group
    from public.group_students gs join public.groups g on g.id = gs.group_id
   where gs.student_id = v_stu.id
   order by g.name limit 1;

  return jsonb_build_object(
    'status', 'ok',
    'kind', v_kind,
    'attendance_id', v_id,
    'student_id', v_stu.id,
    'full_name', v_stu.full_name,
    'group', coalesce(v_group, ''),
    'scanned_at', v_now,
    'verification_status', v_status,
    'has_photo', v_has_photo,
    'verify_deadline', v_deadline
  );
end $$;

-- ---------- Yuzni tasdiqlash ----------

-- Huquq: owner; admin (o'z markazi); o'qituvchi (o'z guruhi o'quvchisi).
-- p_matched = true  -> yozuv tasdiqlanadi, sessiya quriladi, ota-onaga xabar navbati ochiladi.
-- p_matched = false -> urinish sanaladi. 3 marta mos kelmasa yozuv avtomatik bekor qilinadi.
create or replace function public.verify_attendance(
  p_attendance_id bigint,
  p_matched boolean,
  p_score numeric default null
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_att public.attendance%rowtype;
  v_role public.user_role;
  v_center uuid;
  v_attempts int;
  v_now timestamptz := now();
begin
  if auth.uid() is null then
    return jsonb_build_object('status', 'error', 'message', 'not_authenticated');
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

  if v_att.verification_status = 'verified' then
    return jsonb_build_object('status', 'ok', 'verified', true, 'already_verified', true);
  end if;

  if v_att.verify_deadline is null or v_now > v_att.verify_deadline then
    update public.attendance
       set voided_at = v_now,
           voided_by = auth.uid(),
           void_reason = 'Shaxs tasdiqlanmadi (vaqt tugadi)',
           void_notified = true,
           notified = true
     where id = p_attendance_id;
    perform public.rebuild_sessions(v_att.student_id);
    return jsonb_build_object('status', 'expired', 'message', 'deadline_passed');
  end if;

  if p_matched is true then
    update public.attendance
       set verification_status = 'verified',
           verified_at = v_now,
           verified_by = auth.uid(),
           verification_score = p_score,
           notified = false
     where id = p_attendance_id;
    perform public.rebuild_sessions(v_att.student_id);
    return jsonb_build_object('status', 'ok', 'verified', true, 'kind', v_att.kind);
  end if;

  v_attempts := v_att.verification_attempts + 1;
  if v_attempts >= 3 then
    update public.attendance
       set verification_attempts = v_attempts,
           verification_status = 'failed',
           voided_at = v_now,
           voided_by = auth.uid(),
           void_reason = 'Shaxs tasdiqlanmadi',
           void_notified = true,
           notified = true
     where id = p_attendance_id;
    perform public.rebuild_sessions(v_att.student_id);
    return jsonb_build_object('status', 'voided', 'message', 'identity_mismatch', 'attempts', v_attempts);
  end if;

  update public.attendance
     set verification_attempts = v_attempts
   where id = p_attendance_id;

  return jsonb_build_object(
    'status', 'retry',
    'attempts', v_attempts,
    'attempts_left', 3 - v_attempts
  );
end $$;

grant execute on function public.verify_attendance(bigint, boolean, numeric) to authenticated;

-- Muddati o'tgan tasdiqlanmagan yozuvlarni bekor qiladi. Faqat bot (service_role) chaqiradi.
create or replace function public.expire_pending_attendance(p_limit int default 50)
returns int language plpgsql security definer set search_path = public as $$
declare
  v_count int := 0;
  r record;
begin
  for r in
    select id, student_id, verification_status
      from public.attendance
     where voided_at is null
       and verification_status in ('pending', 'no_photo')
       and (verify_deadline is null or verify_deadline < now())
     order by scanned_at asc
     limit greatest(1, least(coalesce(p_limit, 50), 500))
     for update skip locked
  loop
    update public.attendance
       set voided_at = now(),
           voided_by = null,
           void_reason = case
             when r.verification_status = 'no_photo'
               then 'Shaxs tasdiqlanmadi: yuz rasmi yuklanmagan'
             else 'Shaxs tasdiqlanmadi (2 daqiqa ichida tasdiqlanmadi)'
           end,
           void_notified = true,
           notified = true
     where id = r.id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end $$;

revoke all on function public.expire_pending_attendance(int) from public, anon, authenticated;
grant execute on function public.expire_pending_attendance(int) to service_role;

-- ---------- 7:00-9:00 hisoboti uchun xodim chatlari ----------

create table if not exists public.staff_telegram_links (
  id uuid primary key default gen_random_uuid(),
  telegram_user_id bigint not null,
  profile_id uuid references public.profiles(id) on delete set null,
  center_id uuid not null references public.centers(id) on delete cascade,
  role public.user_role not null default 'admin',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (telegram_user_id, center_id)
);
create index if not exists staff_telegram_links_center_idx
  on public.staff_telegram_links (center_id) where is_active = true;

create table if not exists public.report_link_codes (
  code text primary key,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  center_id uuid not null references public.centers(id) on delete cascade,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.attendance_reports (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  report_date date not null,
  sent_at timestamptz not null default now(),
  recipients int not null default 0,
  total int not null default 0,
  unique (center_id, report_date)
);

alter table public.staff_telegram_links enable row level security;
alter table public.report_link_codes enable row level security;
alter table public.attendance_reports enable row level security;

drop policy if exists staff_telegram_links_select on public.staff_telegram_links;
create policy staff_telegram_links_select on public.staff_telegram_links for select to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

grant select on public.staff_telegram_links to authenticated;
grant all on public.staff_telegram_links, public.report_link_codes, public.attendance_reports to service_role;

-- Ilovada 6 xonali bir martalik kod yaratadi. Xodim botga /ulash KOD deb yozadi.
create or replace function public.create_report_link_code()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_code text;
  v_role public.user_role;
  v_center uuid;
  v_exp timestamptz := now() + interval '15 minutes';
  v_try int := 0;
begin
  if auth.uid() is null then
    return jsonb_build_object('status', 'error', 'message', 'not_authenticated');
  end if;
  v_role := public.my_role();
  v_center := public.my_center();
  if v_role not in ('owner', 'admin') or v_center is null then
    return jsonb_build_object('status', 'error', 'message', 'not_allowed');
  end if;

  delete from public.report_link_codes
   where expires_at < now() - interval '1 day' or used_at < now() - interval '1 day';

  loop
    v_try := v_try + 1;
    v_code := (floor(random() * 900000) + 100000)::int::text;
    begin
      insert into public.report_link_codes (code, profile_id, center_id, expires_at)
      values (v_code, auth.uid(), v_center, v_exp);
      exit;
    exception when unique_violation then
      if v_try >= 20 then
        return jsonb_build_object('status', 'error', 'message', 'code_failed');
      end if;
    end;
  end loop;

  return jsonb_build_object('status', 'ok', 'code', v_code, 'expires_at', v_exp);
end $$;

grant execute on function public.create_report_link_code() to authenticated;
revoke all on function public.create_report_link_code() from anon;

-- Bot chaqiradi: kodni tekshiradi va Telegram chatni markazga ulaydi.
create or replace function public.link_report_chat(p_code text, p_telegram_user_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_code public.report_link_codes%rowtype;
  v_prof public.profiles%rowtype;
  v_center_name text;
begin
  if p_telegram_user_id is null then
    return jsonb_build_object('status', 'error', 'message', 'missing_params');
  end if;
  if p_code is null or length(trim(p_code)) = 0 then
    return jsonb_build_object('status', 'error', 'message', 'code_invalid');
  end if;

  select * into v_code from public.report_link_codes
   where code = trim(p_code) for update;
  if not found then
    return jsonb_build_object('status', 'error', 'message', 'code_invalid');
  end if;
  if v_code.used_at is not null then
    return jsonb_build_object('status', 'error', 'message', 'code_used');
  end if;
  if v_code.expires_at < now() then
    return jsonb_build_object('status', 'error', 'message', 'code_expired');
  end if;

  select * into v_prof from public.profiles where id = v_code.profile_id;
  if not found or not v_prof.is_active or v_prof.role not in ('owner', 'admin')
     or v_prof.center_id is distinct from v_code.center_id then
    return jsonb_build_object('status', 'error', 'message', 'not_allowed');
  end if;

  select name into v_center_name from public.centers where id = v_code.center_id;

  insert into public.staff_telegram_links (telegram_user_id, profile_id, center_id, role, is_active)
  values (p_telegram_user_id, v_prof.id, v_code.center_id, v_prof.role, true)
  on conflict (telegram_user_id, center_id) do update
    set profile_id = excluded.profile_id,
        role = excluded.role,
        is_active = true;

  update public.report_link_codes set used_at = now() where code = v_code.code;

  return jsonb_build_object(
    'status', 'ok',
    'full_name', v_prof.full_name,
    'role', v_prof.role,
    'center_id', v_code.center_id,
    'center_name', coalesce(v_center_name, '')
  );
end $$;

revoke all on function public.link_report_chat(text, bigint) from public, anon, authenticated;
grant execute on function public.link_report_chat(text, bigint) to service_role;

-- ---------- Yuz rasmlari uchun yopiq Storage bucket ----------

do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('student-faces', 'student-faces', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
    on conflict (id) do update set public = false, file_size_limit = 5242880;

    execute 'drop policy if exists student_faces_read on storage.objects';
    execute $p$
      create policy student_faces_read on storage.objects for select to authenticated
      using (
        bucket_id = 'student-faces'
        and (
          public.my_role() = 'owner'
          or (public.my_role() in ('admin', 'teacher') and (storage.foldername(name))[1] = public.my_center()::text)
        )
      )
    $p$;

    execute 'drop policy if exists student_faces_insert on storage.objects';
    execute $p$
      create policy student_faces_insert on storage.objects for insert to authenticated
      with check (
        bucket_id = 'student-faces'
        and (
          public.my_role() = 'owner'
          or (public.my_role() = 'admin' and (storage.foldername(name))[1] = public.my_center()::text)
        )
      )
    $p$;

    execute 'drop policy if exists student_faces_update on storage.objects';
    execute $p$
      create policy student_faces_update on storage.objects for update to authenticated
      using (
        bucket_id = 'student-faces'
        and (
          public.my_role() = 'owner'
          or (public.my_role() = 'admin' and (storage.foldername(name))[1] = public.my_center()::text)
        )
      )
      with check (
        bucket_id = 'student-faces'
        and (
          public.my_role() = 'owner'
          or (public.my_role() = 'admin' and (storage.foldername(name))[1] = public.my_center()::text)
        )
      )
    $p$;

    execute 'drop policy if exists student_faces_delete on storage.objects';
    execute $p$
      create policy student_faces_delete on storage.objects for delete to authenticated
      using (
        bucket_id = 'student-faces'
        and (
          public.my_role() = 'owner'
          or (public.my_role() = 'admin' and (storage.foldername(name))[1] = public.my_center()::text)
        )
      )
    $p$;
  end if;
end $$;
