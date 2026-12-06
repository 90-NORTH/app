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
