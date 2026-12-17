-- Afghan Weather: expanded admin controls, hardened for existing production policy.
-- Applied as Supabase migration 20261217165240. Preserve existing data; create missing tables only.
create or replace function public.is_site_manager()
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.site_admins
    where user_id=auth.uid() and role in ('owner','admin'));
$$;
revoke all on function public.is_site_manager() from public;
grant execute on function public.is_site_manager() to authenticated;

create table if not exists public.site_design_settings (
  id text primary key default 'public' check (id='public'),
  settings jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
create table if not exists public.weather_cities (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(trim(name)) between 1 and 80),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  icon text not null default '🌤️',
  sort_order integer not null default 100,
  is_visible boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.road_conditions (
  id uuid primary key default gen_random_uuid(),
  road_name text not null check (char_length(trim(road_name)) between 2 and 160),
  status text not null default 'unknown' check (status in ('open','closed','danger','unknown')),
  cause text,
  details text,
  source text,
  is_published boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
create table if not exists public.site_feedback_reports (
  id uuid primary key default gen_random_uuid(),
  category text not null default 'other',
  message text not null check (char_length(trim(message)) between 2 and 2000),
  location text,
  status text not null default 'new' check (status in ('new','reviewing','resolved','rejected')),
  created_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id)
);
create table if not exists public.admin_audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id),
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.site_design_settings enable row level security;
alter table public.weather_cities enable row level security;
alter table public.road_conditions enable row level security;
alter table public.site_feedback_reports enable row level security;
alter table public.admin_audit_logs enable row level security;

drop policy if exists "Public reads design settings" on public.site_design_settings;
create policy "Public reads design settings" on public.site_design_settings
 for select to anon, authenticated using (true);
drop policy if exists "Managers update design settings" on public.site_design_settings;
create policy "Managers update design settings" on public.site_design_settings
 for all to authenticated using (public.is_site_manager()) with check (public.is_site_manager());

drop policy if exists "Public reads visible cities" on public.weather_cities;
create policy "Public reads visible cities" on public.weather_cities
 for select to anon, authenticated using (is_visible=true);
drop policy if exists "Managers manage cities" on public.weather_cities;
create policy "Managers manage cities" on public.weather_cities
 for all to authenticated using (public.is_site_manager()) with check (public.is_site_manager());

drop policy if exists "Public reads published road status" on public.road_conditions;
create policy "Public reads published road status" on public.road_conditions
 for select to anon, authenticated using (is_published=true);
drop policy if exists "Managers manage roads" on public.road_conditions;
create policy "Managers manage roads" on public.road_conditions
 for all to authenticated using (public.is_site_manager()) with check (public.is_site_manager());

drop policy if exists "Visitors submit reports" on public.site_feedback_reports;
create policy "Visitors submit reports" on public.site_feedback_reports
 for insert to anon, authenticated with check (
   status='new' and char_length(trim(message)) between 2 and 2000
 );
drop policy if exists "Managers review reports" on public.site_feedback_reports;
create policy "Managers review reports" on public.site_feedback_reports
 for all to authenticated using (public.is_site_manager()) with check (public.is_site_manager());

-- Replace the pre-existing broad "any admin" audit-log policy, not add a permissive OR policy.
drop policy if exists "Admins can read audit logs" on public.admin_audit_logs;
drop policy if exists "Managers read audit history" on public.admin_audit_logs;
create policy "Managers read audit history" on public.admin_audit_logs
 for select to authenticated using (public.is_site_manager());

grant select on public.site_design_settings, public.weather_cities, public.road_conditions to anon, authenticated;
grant insert,update,delete,select on public.site_design_settings, public.weather_cities, public.road_conditions to authenticated;
grant insert on public.site_feedback_reports to anon,authenticated;
grant select,update on public.site_feedback_reports to authenticated;
grant select on public.admin_audit_logs to authenticated;
