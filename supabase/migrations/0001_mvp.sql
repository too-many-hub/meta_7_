-- meta_7_ MVP: markazlar, rollar, o'quvchilar, davomat, qurilmalar, ota-ona bog'lanishi

do $$ begin
  create type public.user_role as enum ('owner', 'admin', 'teacher', 'student');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.attendance_kind as enum ('in', 'out');
exception when duplicate_object then null; end $$;

-- ---------- Jadvallar ----------

create table if not exists public.centers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  address text,
  created_at timestamptz not null default now()
);

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role public.user_role not null default 'student',
  full_name text not null default '',
  phone text,
  center_id uuid references public.centers(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.groups (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  name text not null,
  teacher_id uuid references public.profiles(id) on delete set null,
  room text,
  created_at timestamptz not null default now(),
  unique (center_id, name)
);

create table if not exists public.students (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  profile_id uuid unique references public.profiles(id) on delete set null,
  full_name text not null,
  student_code text not null,
  nfc_uid text unique,
  parent_name text,
  parent_phone text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (center_id, student_code)
);

create table if not exists public.group_students (
  group_id uuid not null references public.groups(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  primary key (group_id, student_id)
);

create table if not exists public.devices (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  name text not null,
  location text,
  key_hash text not null unique,
  is_active boolean not null default true,
  last_seen_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.attendance (
  id bigserial primary key,
  center_id uuid not null references public.centers(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  device_id uuid references public.devices(id) on delete set null,
  nfc_uid text not null,
  kind public.attendance_kind not null,
  scanned_at timestamptz not null default now(),
  notified boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists attendance_student_time_idx on public.attendance (student_id, scanned_at desc);
create index if not exists attendance_unnotified_idx on public.attendance (notified) where notified = false;

create table if not exists public.parent_links (
  id uuid primary key default gen_random_uuid(),
  telegram_user_id bigint not null,
  student_id uuid not null references public.students(id) on delete cascade,
  notifications_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  unique (telegram_user_id, student_id)
);

-- 1 qurilma = 1 hisob, 1 hisob = 1 qurilma
create table if not exists public.device_bindings (
  fingerprint text primary key,
  profile_id uuid not null unique references public.profiles(id) on delete cascade,
  bound_at timestamptz not null default now(),
  last_login_at timestamptz
);

create table if not exists public.events (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  title text not null,
  body text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

-- ---------- Yordamchi funksiyalar ----------

-- Qurilma kaliti faqat hash sifatida saqlanadi
create or replace function public.hash_key(p_key text) returns text
language sql immutable set search_path = public as $$
  select encode(sha256(convert_to(p_key, 'UTF8')), 'hex')
$$;

create or replace function public.my_role() returns public.user_role
language sql stable security definer set search_path = public as $$
  select role from public.profiles where id = auth.uid()
$$;

create or replace function public.my_center() returns uuid
language sql stable security definer set search_path = public as $$
  select center_id from public.profiles where id = auth.uid()
$$;

-- Yangi auth foydalanuvchisi uchun profil. Birinchi foydalanuvchi = owner.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_role public.user_role;
begin
  if not exists (select 1 from public.profiles) then
    v_role := 'owner';
  else
    v_role := 'student';
  end if;
  insert into public.profiles (id, role, full_name, phone)
  values (new.id, v_role, coalesce(new.raw_user_meta_data ->> 'full_name', ''), coalesce(new.phone, new.raw_user_meta_data ->> 'phone'));
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Rol va markazni faqat owner (yoki service role / SQL Editor) o'zgartiradi
create or replace function public.guard_profile_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    return new;
  end if;
  if public.my_role() = 'owner' then
    return new;
  end if;
  if old.role = 'owner' then
    raise exception 'NOT_ALLOWED';
  end if;
  if new.role is distinct from old.role
     or new.center_id is distinct from old.center_id
     or new.id is distinct from old.id then
    raise exception 'NOT_ALLOWED';
  end if;
  return new;
end $$;

drop trigger if exists profiles_guard on public.profiles;
create trigger profiles_guard
  before update on public.profiles
  for each row execute function public.guard_profile_update();

-- Owner markaz yaratadi va o'ziga biriktiradi
create or replace function public.create_center(p_name text, p_address text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if public.my_role() is distinct from 'owner' then
    raise exception 'NOT_OWNER';
  end if;
  insert into public.centers (name, address) values (p_name, p_address) returning id into v_id;
  update public.profiles set center_id = v_id where id = auth.uid();
  return v_id;
end $$;

-- O'z ismi va telefonini yangilash
create or replace function public.update_my_profile(p_full_name text, p_phone text default null)
returns void language sql security definer set search_path = public as $$
  update public.profiles set full_name = coalesce(p_full_name, full_name), phone = coalesce(p_phone, phone) where id = auth.uid()
$$;

-- Qurilmani hisobga bog'lash. Boshqa hisobga bog'langan bo'lsa rad etadi.
create or replace function public.bind_device(p_fingerprint text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  if auth.uid() is null then
    return jsonb_build_object('status', 'error', 'message', 'not_authenticated');
  end if;
  select profile_id into v_owner from public.device_bindings where fingerprint = p_fingerprint;
  if found and v_owner <> auth.uid() then
    return jsonb_build_object('status', 'error', 'message', 'device_taken');
  end if;
  insert into public.device_bindings (fingerprint, profile_id)
  values (p_fingerprint, auth.uid())
  on conflict (fingerprint) do update set last_login_at = now();
  return jsonb_build_object('status', 'ok');
exception when unique_violation then
  return jsonb_build_object('status', 'error', 'message', 'user_has_other_device');
end $$;

-- Qurilmani bo'shatish (owner yoki admin)
create or replace function public.unbind_device(p_fingerprint text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_count int;
begin
  delete from public.device_bindings db
  using public.profiles p
  where db.fingerprint = p_fingerprint
    and p.id = db.profile_id
    and (public.my_role() = 'owner' or (public.my_role() = 'admin' and p.center_id = public.my_center()));
  get diagnostics v_count = row_count;
  return jsonb_build_object('status', case when v_count > 0 then 'ok' else 'not_found' end);
end $$;

-- Turniket qurilmasini ro'yxatga olish. Keyin qurilmaga faqat p_key beriladi.
create or replace function public.create_device(p_center_id uuid, p_name text, p_location text, p_key text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if public.my_role() not in ('owner', 'admin') then
    raise exception 'NOT_ALLOWED';
  end if;
  if public.my_role() = 'admin' and p_center_id <> public.my_center() then
    raise exception 'WRONG_CENTER';
  end if;
  insert into public.devices (center_id, name, location, key_hash)
  values (p_center_id, p_name, p_location, public.hash_key(p_key))
  returning id into v_id;
  return v_id;
end $$;

-- NFC tegish: 1-tegish = in, 2-tegish = out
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

grant execute on function public.nfc_scan(text, text) to anon, authenticated;
grant execute on function public.bind_device(text) to authenticated;
grant execute on function public.unbind_device(text) to authenticated;
grant execute on function public.create_center(text, text) to authenticated;
grant execute on function public.create_device(uuid, text, text, text) to authenticated;
grant execute on function public.update_my_profile(text, text) to authenticated;

-- ---------- RLS ----------

alter table public.centers enable row level security;
alter table public.profiles enable row level security;
alter table public.groups enable row level security;
alter table public.students enable row level security;
alter table public.group_students enable row level security;
alter table public.devices enable row level security;
alter table public.attendance enable row level security;
alter table public.parent_links enable row level security;
alter table public.device_bindings enable row level security;
alter table public.events enable row level security;

-- centers
drop policy if exists centers_select on public.centers;
create policy centers_select on public.centers for select to authenticated
  using (public.my_role() = 'owner' or id = public.my_center());
drop policy if exists centers_update_owner on public.centers;
create policy centers_update_owner on public.centers for update to authenticated
  using (public.my_role() = 'owner') with check (public.my_role() = 'owner');

-- profiles
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.my_role() = 'owner' or (public.my_role() in ('admin', 'teacher') and center_id = public.my_center()));
drop policy if exists profiles_update_owner on public.profiles;
create policy profiles_update_owner on public.profiles for update to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- groups
drop policy if exists groups_select on public.groups;
create policy groups_select on public.groups for select to authenticated
  using (public.my_role() = 'owner' or center_id = public.my_center());
drop policy if exists groups_write on public.groups;
create policy groups_write on public.groups for all to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- students
drop policy if exists students_select on public.students;
create policy students_select on public.students for select to authenticated
  using (profile_id = auth.uid() or public.my_role() = 'owner' or (public.my_role() in ('admin', 'teacher') and center_id = public.my_center()));
drop policy if exists students_write on public.students;
create policy students_write on public.students for all to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- group_students
drop policy if exists group_students_select on public.group_students;
create policy group_students_select on public.group_students for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() in ('admin', 'teacher') and exists (select 1 from public.students s where s.id = student_id and s.center_id = public.my_center()))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );
drop policy if exists group_students_write on public.group_students;
create policy group_students_write on public.group_students for all to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and exists (select 1 from public.students s where s.id = student_id and s.center_id = public.my_center())))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and exists (select 1 from public.students s where s.id = student_id and s.center_id = public.my_center())));

-- devices
drop policy if exists devices_select on public.devices;
create policy devices_select on public.devices for select to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));
drop policy if exists devices_write on public.devices;
create policy devices_write on public.devices for all to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- attendance
drop policy if exists attendance_select on public.attendance;
create policy attendance_select on public.attendance for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() in ('admin', 'teacher') and center_id = public.my_center())
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );
drop policy if exists attendance_write on public.attendance;
create policy attendance_write on public.attendance for all to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- parent_links (faqat service role va owner/admin o'qiydi; bot service role bilan ishlaydi)
drop policy if exists parent_links_select on public.parent_links;
create policy parent_links_select on public.parent_links for select to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and exists (select 1 from public.students s where s.id = student_id and s.center_id = public.my_center())));

-- device_bindings
drop policy if exists device_bindings_select on public.device_bindings;
create policy device_bindings_select on public.device_bindings for select to authenticated
  using (profile_id = auth.uid() or public.my_role() = 'owner' or (public.my_role() = 'admin' and exists (select 1 from public.profiles p where p.id = profile_id and p.center_id = public.my_center())));

-- events
drop policy if exists events_select on public.events;
create policy events_select on public.events for select to authenticated
  using (public.my_role() = 'owner' or center_id = public.my_center());
drop policy if exists events_write on public.events;
create policy events_write on public.events for all to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));
