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
