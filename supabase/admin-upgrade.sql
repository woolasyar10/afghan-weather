-- Afghan Weather: visitor analytics and owner-managed admins
-- Run this entire script in Supabase SQL Editor.
create table if not exists public.site_visit_daily (
  visit_date date primary key,
  visits bigint not null default 0 check (visits >= 0)
);
alter table public.site_visit_daily enable row level security;
revoke all on public.site_visit_daily from anon, authenticated;

create or replace function public.record_site_visit()
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.site_visit_daily(visit_date, visits)
  values ((now() at time zone 'Asia/Kabul')::date, 1)
  on conflict (visit_date) do update set visits = public.site_visit_daily.visits + 1;
end; $$;

create or replace function public.get_site_visit_stats()
returns table(total_visits bigint, today_visits bigint)
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.site_admins where user_id = auth.uid() and role in ('owner','admin')) then
    raise exception 'not authorized';
  end if;
  return query
  select coalesce(sum(v.visits),0)::bigint,
         coalesce(sum(v.visits) filter (where v.visit_date = (now() at time zone 'Asia/Kabul')::date),0)::bigint
  from public.site_visit_daily v;
end; $$;

revoke all on function public.record_site_visit() from public;
grant execute on function public.record_site_visit() to anon, authenticated;
revoke all on function public.get_site_visit_stats() from public, anon;
grant execute on function public.get_site_visit_stats() to authenticated;

create or replace function public.is_site_owner()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.site_admins where user_id = auth.uid() and role = 'owner');
$$;
revoke all on function public.is_site_owner() from public;
grant execute on function public.is_site_owner() to authenticated;

drop policy if exists "Owner can manage admin records" on public.site_admins;
create policy "Owner can manage admin records" on public.site_admins for all to authenticated
using (public.is_site_owner())
with check (public.is_site_owner());

drop policy if exists "Admins can read own admin record" on public.site_admins;
create policy "Admins can read own admin record" on public.site_admins for select to authenticated
using (auth.uid() = user_id);
