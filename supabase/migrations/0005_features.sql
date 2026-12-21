-- meta_7_ 3-bosqich:
--   1) uy vazifalari (homework) va topshirilgan javoblar (homework_submissions)
--   2) o'qituvchi <-> o'quvchi maxfiy chati (messages)
--   3) ariza (applications) — saytdan mehmon ham qoldiradi
--   4) noma'lum NFC kartalar (unknown_scans) — yangi breloqni ilovada o'quvchiga biriktirish
--   5) AI chat: egasi (profile_id) bo'yicha; o'qituvchi/ega ham sinab ko'radi
-- 0004 dan keyin SQL Editor da bir marta Run qiling.

-- ---------- profiles: o'quvchi o'z o'qituvchisini ko'radi (chat kontaktlari uchun) ----------

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (
    id = auth.uid()
    or public.my_role() = 'owner'
    or (public.my_role() in ('admin', 'teacher') and center_id = public.my_center())
    or (public.my_role() = 'student' and exists (
      select 1 from public.groups g
      join public.group_students gs on gs.group_id = g.id
      join public.students s on s.id = gs.student_id
      where g.teacher_id = profiles.id and s.profile_id = auth.uid()
    ))
  );

-- ---------- Uy vazifalari ----------

create table if not exists public.homework (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  group_id uuid not null references public.groups(id) on delete cascade,
  teacher_id uuid references public.profiles(id) on delete set null,
  title text not null,
  description text,
  due_date date,
  created_at timestamptz not null default now()
);
create index if not exists homework_group_idx on public.homework (group_id, created_at desc);

create table if not exists public.homework_submissions (
  id uuid primary key default gen_random_uuid(),
  homework_id uuid not null references public.homework(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  content text,
  link text,
  submitted_at timestamptz not null default now(),
  status text not null default 'submitted' check (status in ('submitted', 'checked', 'returned')),
  teacher_comment text,
  checked_by uuid references public.profiles(id) on delete set null,
  checked_at timestamptz,
  unique (homework_id, student_id)
);
create index if not exists homework_submissions_student_idx on public.homework_submissions (student_id, submitted_at desc);

alter table public.homework enable row level security;
alter table public.homework_submissions enable row level security;

drop policy if exists homework_select on public.homework;
create policy homework_select on public.homework for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and center_id = public.my_center() and public.teacher_has_group(group_id))
    or (public.my_role() = 'student' and exists (
      select 1 from public.group_students gs
      join public.students s on s.id = gs.student_id
      where gs.group_id = homework.group_id and s.profile_id = auth.uid()))
  );

drop policy if exists homework_write on public.homework;
create policy homework_write on public.homework for all to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and center_id = public.my_center() and public.teacher_has_group(group_id))
  )
  with check (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and center_id = public.my_center() and public.teacher_has_group(group_id))
  );

drop policy if exists homework_submissions_select on public.homework_submissions;
create policy homework_submissions_select on public.homework_submissions for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and exists (
      select 1 from public.homework h where h.id = homework_id and h.center_id = public.my_center()))
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );

drop policy if exists homework_submissions_insert on public.homework_submissions;
create policy homework_submissions_insert on public.homework_submissions for insert to authenticated
  with check (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and exists (
      select 1 from public.homework h where h.id = homework_id and h.center_id = public.my_center()))
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );

drop policy if exists homework_submissions_update on public.homework_submissions;
create policy homework_submissions_update on public.homework_submissions for update to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and exists (
      select 1 from public.homework h where h.id = homework_id and h.center_id = public.my_center()))
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  )
  with check (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and exists (
      select 1 from public.homework h where h.id = homework_id and h.center_id = public.my_center()))
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );

-- O'quvchi javobni tahrirlaydi, lekin holat/izohni o'zi o'zgartira olmaydi
create or replace function public.homework_submissions_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.my_role() = 'student' then
    if tg_op = 'INSERT' then
      new.status := 'submitted';
      new.teacher_comment := null;
      new.checked_by := null;
      new.checked_at := null;
    else
      new.status := old.status;
      new.teacher_comment := old.teacher_comment;
      new.checked_by := old.checked_by;
      new.checked_at := old.checked_at;
      new.homework_id := old.homework_id;
      new.student_id := old.student_id;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists homework_submissions_guard on public.homework_submissions;
create trigger homework_submissions_guard
  before insert or update on public.homework_submissions
  for each row execute function public.homework_submissions_guard();

-- ---------- O'qituvchi <-> o'quvchi maxfiy chati ----------

create or replace function public.can_message(p_a uuid, p_b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_a is not null and p_b is not null and p_a <> p_b and exists (
    select 1
    from public.profiles a
    join public.profiles b on b.id = p_b
    where a.id = p_a
      and a.center_id is not null
      and a.center_id = b.center_id
      and (
        a.role in ('owner', 'admin')
        or b.role in ('owner', 'admin')
        or exists (
          select 1 from public.students s
          join public.group_students gs on gs.student_id = s.id
          join public.groups g on g.id = gs.group_id
          where g.teacher_id in (p_a, p_b) and s.profile_id in (p_a, p_b)
        )
      )
  )
$$;

create table if not exists public.messages (
  id bigserial primary key,
  center_id uuid not null references public.centers(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (length(trim(body)) > 0),
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists messages_pair_idx on public.messages (sender_id, receiver_id, created_at desc);
create index if not exists messages_receiver_idx on public.messages (receiver_id, read_at);

alter table public.messages enable row level security;

drop policy if exists messages_select on public.messages;
create policy messages_select on public.messages for select to authenticated
  using (sender_id = auth.uid() or receiver_id = auth.uid());

drop policy if exists messages_insert on public.messages;
create policy messages_insert on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and public.can_message(sender_id, receiver_id));

drop policy if exists messages_update on public.messages;
create policy messages_update on public.messages for update to authenticated
  using (receiver_id = auth.uid())
  with check (receiver_id = auth.uid());

-- ---------- Ariza (mehmon ham qoldiradi) ----------

create table if not exists public.applications (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  full_name text not null,
  phone text not null,
  child_name text not null,
  child_birth_year int,
  note text,
  status text not null default 'new' check (status in ('new', 'accepted', 'rejected')),
  handled_by uuid references public.profiles(id) on delete set null,
  handled_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists applications_center_idx on public.applications (center_id, created_at desc);

alter table public.applications enable row level security;

drop policy if exists applications_select on public.applications;
create policy applications_select on public.applications for select to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

drop policy if exists applications_update on public.applications;
create policy applications_update on public.applications for update to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

drop policy if exists applications_delete on public.applications;
create policy applications_delete on public.applications for delete to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

create or replace function public.list_public_centers()
returns table (id uuid, name text)
language sql stable security definer set search_path = public as $$
  select c.id, c.name from public.centers c order by c.name
$$;

create or replace function public.submit_application(
  p_center_id uuid,
  p_full_name text,
  p_phone text,
  p_child_name text,
  p_child_birth_year int default null,
  p_note text default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if p_full_name is null or length(trim(p_full_name)) < 3 then
    raise exception 'INVALID_NAME';
  end if;
  if p_phone is null or length(trim(p_phone)) < 7 then
    raise exception 'INVALID_PHONE';
  end if;
  if p_child_name is null or length(trim(p_child_name)) < 3 then
    raise exception 'INVALID_CHILD';
  end if;
  if p_center_id is null or not exists (select 1 from public.centers where id = p_center_id) then
    raise exception 'CENTER_NOT_FOUND';
  end if;
  insert into public.applications (center_id, full_name, phone, child_name, child_birth_year, note)
  values (
    p_center_id,
    trim(p_full_name),
    trim(p_phone),
    trim(p_child_name),
    p_child_birth_year,
    nullif(trim(coalesce(p_note, '')), '')
  )
  returning id into v_id;
  return v_id;
end $$;

-- ---------- Noma'lum NFC kartalar (yangi breloqni biriktirish uchun) ----------

create table if not exists public.unknown_scans (
  id bigserial primary key,
  center_id uuid not null references public.centers(id) on delete cascade,
  device_id uuid references public.devices(id) on delete set null,
  uid text not null,
  scanned_at timestamptz not null default now()
);
create index if not exists unknown_scans_center_idx on public.unknown_scans (center_id, scanned_at desc);

alter table public.unknown_scans enable row level security;

drop policy if exists unknown_scans_select on public.unknown_scans;
create policy unknown_scans_select on public.unknown_scans for select to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- nfc_scan: noma'lum kartani ham yozib qo'yadi (ilovada biriktirish uchun)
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
   where student_id = v_stu.id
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

-- ---------- AI chat: o'qituvchi/ega ham ishlata oladi ----------

alter table public.ai_chats add column if not exists profile_id uuid references public.profiles(id) on delete cascade;
alter table public.ai_chats alter column student_id drop not null;

drop policy if exists ai_chats_select on public.ai_chats;
create policy ai_chats_select on public.ai_chats for select to authenticated
  using (
    profile_id = auth.uid()
    or public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'student' and exists (
      select 1 from public.students s where s.id = ai_chats.student_id and s.profile_id = auth.uid()))
  );

drop policy if exists ai_chats_insert on public.ai_chats;
create policy ai_chats_insert on public.ai_chats for insert to authenticated
  with check (
    (profile_id = auth.uid() and center_id = public.my_center())
    or public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'student' and center_id = public.my_center() and exists (
      select 1 from public.students s where s.id = ai_chats.student_id and s.profile_id = auth.uid()))
  );

drop policy if exists ai_messages_select on public.ai_messages;
create policy ai_messages_select on public.ai_messages for select to authenticated
  using (
    exists (
      select 1 from public.ai_chats c
      where c.id = chat_id and (
        c.profile_id = auth.uid()
        or public.my_role() = 'owner'
        or (public.my_role() = 'admin' and c.center_id = public.my_center())
        or (public.my_role() = 'student' and exists (
          select 1 from public.students s where s.id = c.student_id and s.profile_id = auth.uid()))
      )
    )
  );

drop policy if exists ai_messages_insert on public.ai_messages;
create policy ai_messages_insert on public.ai_messages for insert to authenticated
  with check (
    exists (
      select 1 from public.ai_chats c
      where c.id = chat_id and (
        c.profile_id = auth.uid()
        or public.my_role() = 'owner'
        or (public.my_role() = 'admin' and c.center_id = public.my_center())
        or (public.my_role() = 'student' and exists (
          select 1 from public.students s where s.id = c.student_id and s.profile_id = auth.uid()))
      )
    )
  );

-- ---------- Huquqlar ----------

grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant execute on all functions in schema public to authenticated;

grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;

grant execute on function public.list_public_centers() to anon, authenticated;
grant execute on function public.submit_application(uuid, text, text, text, int, text) to anon, authenticated;

-- ---------- Realtime ----------

do $$
declare
  t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['messages', 'homework', 'homework_submissions', 'applications'] loop
      begin
        execute format('alter publication supabase_realtime add table public.%I', t);
      exception when duplicate_object then null;
      end;
    end loop;
  end if;
end $$;
