-- meta_7_ 2-bosqich poydevori:
--   1) rejadagi qolgan jadvallar (jadval, sessiya, baho, rag'bat/jarima,
--      ticket, onlayn dars, AI chat, audit log) va ularning RLS qoidalari
--   2) o'qituvchi filtri: o'qituvchi faqat O'Z guruhlari va o'z o'quvchilarini ko'radi
--   3) real vaqt (realtime) uchun jadvallar
-- 0003 dan keyin SQL Editor da bir marta Run qiling.

-- ---------- Yordamchi funksiyalar (o'qituvchi filtri) ----------

create or replace function public.teacher_has_group(p_group_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.groups g
    where g.id = p_group_id and g.teacher_id = auth.uid()
  )
$$;

create or replace function public.teacher_has_student(p_student_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.group_students gs
    join public.groups g on g.id = gs.group_id
    where gs.student_id = p_student_id and g.teacher_id = auth.uid()
  )
$$;

-- ---------- Yangi jadvallar ----------

-- Dars jadvali: 1 = Dushanba ... 7 = Yakshanba
create table if not exists public.schedule (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  group_id uuid not null references public.groups(id) on delete cascade,
  day_of_week smallint not null check (day_of_week between 1 and 7),
  start_time time not null,
  end_time time not null,
  room text,
  created_at timestamptz not null default now(),
  unique (group_id, day_of_week, start_time)
);
create index if not exists schedule_center_idx on public.schedule (center_id, day_of_week);

-- Kunlik kirish/chiqish juftligi. attendance yozuvidan trigger orqali to'ldiriladi.
create table if not exists public.sessions (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  check_in timestamptz not null,
  check_out timestamptz,
  duration_minutes int,
  created_at timestamptz not null default now()
);
create index if not exists sessions_student_idx on public.sessions (student_id, check_in desc);
create index if not exists sessions_open_idx on public.sessions (student_id) where check_out is null;

create table if not exists public.grades (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  group_id uuid references public.groups(id) on delete set null,
  teacher_id uuid references public.profiles(id) on delete set null,
  subject text,
  score numeric(6,2) not null,
  max_score numeric(6,2) not null default 100,
  comment text,
  graded_at date not null default current_date,
  created_at timestamptz not null default now()
);
create index if not exists grades_student_idx on public.grades (student_id, graded_at desc);

create table if not exists public.rewards_fines (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  kind text not null check (kind in ('reward', 'fine')),
  title text not null,
  amount numeric(12,2) not null default 0,
  reason text,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists rewards_fines_student_idx on public.rewards_fines (student_id, created_at desc);

create table if not exists public.tickets (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  group_id uuid references public.groups(id) on delete set null,
  subject text not null,
  body text not null,
  status text not null default 'open' check (status in ('open', 'answered', 'closed')),
  answer text,
  answered_by uuid references public.profiles(id) on delete set null,
  answered_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists tickets_center_idx on public.tickets (center_id, created_at desc);

create table if not exists public.online_lessons (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  group_id uuid not null references public.groups(id) on delete cascade,
  title text not null,
  link text not null,
  starts_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.ai_chats (
  id uuid primary key default gen_random_uuid(),
  center_id uuid not null references public.centers(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  title text,
  created_at timestamptz not null default now()
);

create table if not exists public.ai_messages (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid not null references public.ai_chats(id) on delete cascade,
  role text not null check (role in ('user', 'assistant')),
  content text not null,
  created_at timestamptz not null default now()
);
create index if not exists ai_messages_chat_idx on public.ai_messages (chat_id, created_at);

create table if not exists public.audit_log (
  id bigserial primary key,
  center_id uuid references public.centers(id) on delete cascade,
  actor_id uuid references public.profiles(id) on delete set null,
  action text not null,
  entity_type text,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists audit_log_center_idx on public.audit_log (center_id, created_at desc);

-- ---------- attendance -> sessions trigger ----------

create or replace function public.sessions_on_attendance() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'in' then
    -- Avvalgi ochiq sessiya qolgan bo'lsa, uni yopamiz.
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

drop trigger if exists on_attendance_session on public.attendance;
create trigger on_attendance_session
  after insert on public.attendance
  for each row execute function public.sessions_on_attendance();

-- ---------- O'qituvchi filtri: mavjud RLS qoidalarini yangilash ----------

-- groups: teacher faqat o'z guruhlari, student faqat o'z guruhlari
drop policy if exists groups_select on public.groups;
create policy groups_select on public.groups for select to authenticated
  using (
    public.my_role() = 'owner'
    or (center_id = public.my_center() and (
      public.my_role() = 'admin'
      or (public.my_role() = 'teacher' and teacher_id = auth.uid())
      or (public.my_role() = 'student' and exists (
        select 1 from public.group_students gs
        join public.students s on s.id = gs.student_id
        where gs.group_id = groups.id and s.profile_id = auth.uid()))
    ))
  );

-- students: teacher faqat o'z guruhlaridagi o'quvchilar
drop policy if exists students_select on public.students;
create policy students_select on public.students for select to authenticated
  using (
    profile_id = auth.uid()
    or public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and center_id = public.my_center() and public.teacher_has_student(id))
  );

-- group_students: teacher faqat o'z guruhlari
drop policy if exists group_students_select on public.group_students;
create policy group_students_select on public.group_students for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and exists (
      select 1 from public.students s where s.id = student_id and s.center_id = public.my_center()))
    or (public.my_role() = 'teacher' and public.teacher_has_group(group_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );

-- attendance: teacher faqat o'z guruhlaridagi o'quvchilar davomati
drop policy if exists attendance_select on public.attendance;
create policy attendance_select on public.attendance for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and center_id = public.my_center() and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );

-- ---------- Yangi jadvallar uchun RLS ----------

alter table public.schedule enable row level security;
alter table public.sessions enable row level security;
alter table public.grades enable row level security;
alter table public.rewards_fines enable row level security;
alter table public.tickets enable row level security;
alter table public.online_lessons enable row level security;
alter table public.ai_chats enable row level security;
alter table public.ai_messages enable row level security;
alter table public.audit_log enable row level security;

-- schedule
drop policy if exists schedule_select on public.schedule;
create policy schedule_select on public.schedule for select to authenticated
  using (
    public.my_role() = 'owner'
    or (center_id = public.my_center() and (
      public.my_role() = 'admin'
      or (public.my_role() = 'teacher' and public.teacher_has_group(group_id))
      or (public.my_role() = 'student' and exists (
        select 1 from public.group_students gs
        join public.students s on s.id = gs.student_id
        where gs.group_id = schedule.group_id and s.profile_id = auth.uid()))
    ))
  );
drop policy if exists schedule_write on public.schedule;
create policy schedule_write on public.schedule for all to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- sessions (yozuvni faqat trigger yozadi)
drop policy if exists sessions_select on public.sessions;
create policy sessions_select on public.sessions for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and center_id = public.my_center() and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );

-- grades: o'qituvchi o'z o'quvchilariga baho qo'yadi
drop policy if exists grades_select on public.grades;
create policy grades_select on public.grades for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );
drop policy if exists grades_write on public.grades;
create policy grades_write on public.grades for all to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and center_id = public.my_center() and public.teacher_has_student(student_id))
  )
  with check (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and center_id = public.my_center() and public.teacher_has_student(student_id))
  );

-- rewards_fines: yozish faqat owner/admin
drop policy if exists rewards_fines_select on public.rewards_fines;
create policy rewards_fines_select on public.rewards_fines for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );
drop policy if exists rewards_fines_write on public.rewards_fines;
create policy rewards_fines_write on public.rewards_fines for all to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()))
  with check (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- tickets: o'quvchi savol yozadi, o'qituvchi/admin javob beradi
drop policy if exists tickets_select on public.tickets;
create policy tickets_select on public.tickets for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
    or exists (select 1 from public.students s where s.id = student_id and s.profile_id = auth.uid())
  );
drop policy if exists tickets_insert on public.tickets;
create policy tickets_insert on public.tickets for insert to authenticated
  with check (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'student' and center_id = public.my_center() and exists (
      select 1 from public.students s where s.id = tickets.student_id and s.profile_id = auth.uid()))
  );
drop policy if exists tickets_update on public.tickets;
create policy tickets_update on public.tickets for update to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
  )
  with check (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and public.teacher_has_student(student_id))
  );

-- online_lessons: o'qituvchi o'z guruhiga dars havolasi qo'shadi
drop policy if exists online_lessons_select on public.online_lessons;
create policy online_lessons_select on public.online_lessons for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'teacher' and public.teacher_has_group(group_id))
    or exists (
      select 1 from public.group_students gs
      join public.students s on s.id = gs.student_id
      where gs.group_id = online_lessons.group_id and s.profile_id = auth.uid())
  );
drop policy if exists online_lessons_write on public.online_lessons;
create policy online_lessons_write on public.online_lessons for all to authenticated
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

-- ai_chats / ai_messages (AI Edge Function service_role bilan yozadi)
drop policy if exists ai_chats_select on public.ai_chats;
create policy ai_chats_select on public.ai_chats for select to authenticated
  using (
    public.my_role() = 'owner'
    or (public.my_role() = 'admin' and center_id = public.my_center())
    or (public.my_role() = 'student' and exists (
      select 1 from public.students s where s.id = ai_chats.student_id and s.profile_id = auth.uid()))
  );
drop policy if exists ai_chats_insert on public.ai_chats;
create policy ai_chats_insert on public.ai_chats for insert to authenticated
  with check (
    public.my_role() = 'owner'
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
        public.my_role() = 'owner'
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
        public.my_role() = 'owner'
        or (public.my_role() = 'admin' and c.center_id = public.my_center())
        or (public.my_role() = 'student' and exists (
          select 1 from public.students s where s.id = c.student_id and s.profile_id = auth.uid()))
      )
    )
  );

-- audit_log: faqat owner/admin o'qiydi. Yozish faqat server (security definer / service_role) dan.
drop policy if exists audit_log_select on public.audit_log;
create policy audit_log_select on public.audit_log for select to authenticated
  using (public.my_role() = 'owner' or (public.my_role() = 'admin' and center_id = public.my_center()));

-- ---------- Huquqlar ----------

grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant execute on all functions in schema public to authenticated;

grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;

-- ---------- Realtime ----------
-- Supabase loyihasida mavjud bo'lsa, jadvallarni real vaqt nashriga qo'shamiz.
-- Lokal Postgres (test) da bu nashr yo'q, shuning uchun tekshirib qo'shamiz.
do $$
declare
  t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['attendance', 'events', 'students', 'groups', 'devices', 'schedule'] loop
      begin
        execute format('alter publication supabase_realtime add table public.%I', t);
      exception when duplicate_object then null;
      end;
    end loop;
  end if;
end $$;
