-- Эксперт Авто: база кредитных заявок.
-- Выполнить один раз: Supabase → SQL Editor → New query → вставить всё → Run.

create table if not exists public.managers (
  user_id uuid primary key references auth.users(id) on delete cascade,
  name text,
  created_at timestamptz not null default now()
);

create table if not exists public.applications (
  id uuid primary key default gen_random_uuid(),
  code text not null default ('EA-' || upper(substr(md5(random()::text), 1, 6))),
  created_at timestamptz not null default now(),
  source text not null default 'site' check (source in ('site', 'manager')),
  client text not null check (char_length(client) between 1 and 120),
  phone text not null check (char_length(phone) between 5 and 30),
  income bigint check (income is null or income between 0 and 100000000000),
  job text check (job is null or char_length(job) <= 200),
  car text not null check (char_length(car) between 1 and 120),
  price bigint not null check (price between 0 and 1000000000000),
  down bigint not null default 0 check (down >= 0),
  term int not null default 60 check (term between 1 and 120),
  consent boolean not null check (consent),
  note text check (note is null or char_length(note) <= 2000),
  banks jsonb not null default '[]'::jsonb
);

create index if not exists applications_created_idx on public.applications (created_at desc);

alter table public.managers enable row level security;
alter table public.applications enable row level security;

create or replace function public.is_manager() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.managers where user_id = auth.uid());
$$;

-- Менеджер видит только свою запись в списке менеджеров.
drop policy if exists "manager reads self" on public.managers;
create policy "manager reads self" on public.managers
  for select to authenticated using (user_id = auth.uid());

-- Посетитель сайта может только ОТПРАВИТЬ заявку: без чтения, правки и удаления.
drop policy if exists "site can submit" on public.applications;
create policy "site can submit" on public.applications
  for insert to anon
  with check (source = 'site' and consent and banks = '[]'::jsonb);

-- Менеджеры работают со всеми заявками.
drop policy if exists "managers read" on public.applications;
create policy "managers read" on public.applications
  for select to authenticated using (public.is_manager());
drop policy if exists "managers insert" on public.applications;
create policy "managers insert" on public.applications
  for insert to authenticated with check (public.is_manager());
drop policy if exists "managers update" on public.applications;
create policy "managers update" on public.applications
  for update to authenticated using (public.is_manager()) with check (public.is_manager());
drop policy if exists "managers delete" on public.applications;
create policy "managers delete" on public.applications
  for delete to authenticated using (public.is_manager());

-- Доступ через Data API (нужен, если при создании проекта не включено
-- «Автоматическое предоставление доступа к новым таблицам»). Права всё равно ограничены политиками выше.
grant usage on schema public to anon, authenticated;
grant insert on public.applications to anon;
grant select, insert, update, delete on public.applications to authenticated;
grant select on public.managers to authenticated;
grant execute on function public.is_manager() to anon, authenticated;

-- После того как создадите пользователя в Authentication → Users,
-- сделайте его менеджером (подставьте его e-mail):
-- insert into public.managers (user_id, name)
--   select id, 'Менеджер' from auth.users where email = 'manager@example.com';
