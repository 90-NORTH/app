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
