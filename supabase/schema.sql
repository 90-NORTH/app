-- 90 NORTH: database, beveiliging en foto-opslag
create table if not exists public.profiles(
  id uuid primary key references auth.users on delete cascade,
  email text,
  name text,
  role text not null default 'client' check (role in ('client','coach')),
  plan text not null default 'compass' check (plan in ('compass','expedition','commit')),
  start_date date not null default current_date,
  training jsonb,
  training_note text,
  coach_note text,
  created_at timestamptz not null default now()
);
create table if not exists public.client_state(
  user_id uuid primary key references public.profiles(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create or replace function public.is_coach() returns boolean
language sql security definer set search_path = public stable as $$
  select exists(select 1 from profiles where id = auth.uid() and role = 'coach')
$$;

-- nieuw account -> profiel
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles(id, email, name) values (new.id, new.email, split_part(new.email, '@', 1));
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- klanten kunnen hun pakket, rol, schema en coachbericht niet zelf wijzigen
create or replace function public.protect_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not is_coach() then  -- SQL Editor (geen gebruiker) mag alles
    new.role := old.role; new.plan := old.plan; new.start_date := old.start_date;
    new.training := old.training; new.training_note := old.training_note; new.coach_note := old.coach_note;
  end if;
  return new;
end $$;
drop trigger if exists protect_profile on public.profiles;
create trigger protect_profile before update on public.profiles
  for each row execute function public.protect_profile();

alter table public.profiles enable row level security;
alter table public.client_state enable row level security;

create policy "profiles_read" on public.profiles for select using (id = auth.uid() or public.is_coach());
create policy "profiles_update" on public.profiles for update using (id = auth.uid() or public.is_coach());
create policy "state_read" on public.client_state for select using (user_id = auth.uid() or public.is_coach());
create policy "state_insert" on public.client_state for insert with check (user_id = auth.uid());
create policy "state_update" on public.client_state for update using (user_id = auth.uid()) with check (user_id = auth.uid());

-- besloten foto-opslag: klant ziet alleen eigen map, coach ziet alles
insert into storage.buckets(id, name, public) values ('photos', 'photos', false) on conflict (id) do nothing;
create policy "photos_insert_own" on storage.objects for insert
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "photos_update_own" on storage.objects for update
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "photos_read" on storage.objects for select
  using (bucket_id = 'photos' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_coach()));

-- NA je eerste inlog: maak jezelf coach (vervang het e-mailadres)
-- update public.profiles set role = 'coach' where email = 'JOUW@EMAIL';
-- 90 NORTH: follow-up (berichten per check-in, gezien-status coach)
alter table public.profiles add column if not exists coach_seen_at timestamptz;

create table if not exists public.messages(
  id bigint generated always as identity primary key,
  client_id uuid not null references public.profiles(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  ref text,
  body text not null check (length(body) between 1 and 4000),
  created_at timestamptz not null default now()
);
create index if not exists messages_client_idx on public.messages(client_id, created_at);
alter table public.messages enable row level security;
drop policy if exists "msg_read" on public.messages;
drop policy if exists "msg_insert" on public.messages;
create policy "msg_read" on public.messages for select using (client_id = auth.uid() or public.is_coach());
create policy "msg_insert" on public.messages for insert
  with check (author_id = auth.uid() and (client_id = auth.uid() or public.is_coach()));
-- 90 NORTH: eigen eetschema per klant
alter table public.profiles add column if not exists meal_plan jsonb;
alter table public.profiles add column if not exists meal_note text;

create or replace function public.protect_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not is_coach() then
    new.role := old.role; new.plan := old.plan; new.start_date := old.start_date;
    new.training := old.training; new.training_note := old.training_note; new.coach_note := old.coach_note;
    new.meal_plan := old.meal_plan; new.meal_note := old.meal_note;
  end if;
  return new;
end $$;
-- 90 NORTH: AI-schatting maaltijdfoto's, limiet 10 per klant per dag
create table if not exists public.ai_usage(
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  count int not null default 0,
  primary key (user_id, day)
);
alter table public.ai_usage enable row level security; -- geen policies: alleen de server (Edge Function) kan erbij

create or replace function public.ai_use(uid uuid, d date, lim int) returns boolean
language plpgsql security definer set search_path = public as $$
declare c int;
begin
  insert into ai_usage(user_id, day, count) values (uid, d, 1)
  on conflict (user_id, day) do update set count = ai_usage.count + 1 where ai_usage.count < lim
  returning count into c;
  return c is not null;
end $$;
revoke execute on function public.ai_use(uuid, date, int) from public, anon, authenticated;
