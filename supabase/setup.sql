-- Afghan Weather production foundation
-- Run this entire file once in Supabase SQL Editor.
-- Safe to re-run: existing named policies are dropped and recreated.

create extension if not exists pgcrypto;

create table if not exists public.site_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'admin'
    check (role in ('owner','admin','editor')),
  created_at timestamptz not null default now()
);

create table if not exists public.site_comments (
  id uuid primary key default gen_random_uuid(),
  display_name varchar(60) not null,
  message varchar(1200) not null,
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  constraint site_comments_name_length check (char_length(trim(display_name)) between 1 and 60),
  constraint site_comments_message_length check (char_length(trim(message)) between 2 and 1200)
);

create table if not exists public.weather_media (
  id uuid primary key default gen_random_uuid(),
  title varchar(180) not null,
  description text,
  image_path text not null,
  category text not null default 'weather',
  target_scope text not null default 'all'
    check (target_scope in ('all','province','city')),
  target_name varchar(120),
  is_published boolean not null default false,
  active_from timestamptz,
  active_until timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.weather_alerts (
  id uuid primary key default gen_random_uuid(),
  title varchar(180) not null,
  message text not null,
  severity text not null default 'info'
    check (severity in ('info','warning','danger')),
  target_scope text not null default 'all'
    check (target_scope in ('all','province','city')),
  target_name varchar(120),
  is_published boolean not null default false,
  active_from timestamptz,
  active_until timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.admin_audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id),
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists site_comments_status_created_idx on public.site_comments(status, created_at desc);
create index if not exists weather_media_publish_created_idx on public.weather_media(is_published, created_at desc);
create index if not exists weather_alerts_publish_created_idx on public.weather_alerts(is_published, created_at desc);

alter table public.site_admins enable row level security;
alter table public.site_comments enable row level security;
alter table public.weather_media enable row level security;
alter table public.weather_alerts enable row level security;
alter table public.admin_audit_logs enable row level security;

create or replace function public.is_site_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.site_admins
    where user_id = auth.uid()
  );
$$;

-- Remove policies from earlier setup attempts so this script is repeatable.
drop policy if exists "Admins can read own admin record" on public.site_admins;
drop policy if exists "Anyone can read approved comments" on public.site_comments;
drop policy if exists "Visitors can submit pending comments" on public.site_comments;
drop policy if exists "Admins can manage comments" on public.site_comments;
drop policy if exists "Public can read published weather media" on public.weather_media;
drop policy if exists "Admins can manage weather media" on public.weather_media;
drop policy if exists "Public can read active weather alerts" on public.weather_alerts;
drop policy if exists "Admins can manage weather alerts" on public.weather_alerts;
drop policy if exists "Admins can read audit logs" on public.admin_audit_logs;
drop policy if exists "Public can view weather images" on storage.objects;
drop policy if exists "Admins can upload weather images" on storage.objects;
drop policy if exists "Admins can update weather images" on storage.objects;
drop policy if exists "Admins can delete weather images" on storage.objects;

create policy "Admins can read own admin record"
on public.site_admins for select to authenticated
using (user_id = auth.uid());

create policy "Anyone can read approved comments"
on public.site_comments for select to anon, authenticated
using (status = 'approved');

create policy "Visitors can submit pending comments"
on public.site_comments for insert to anon, authenticated
with check (
  status = 'pending'
  and char_length(trim(display_name)) between 1 and 60
  and char_length(trim(message)) between 2 and 1200
);

create policy "Admins can manage comments"
on public.site_comments for all to authenticated
using (public.is_site_admin())
with check (public.is_site_admin());

create policy "Public can read published weather media"
on public.weather_media for select to anon, authenticated
using (
  is_published = true
  and (active_from is null or active_from <= now())
  and (active_until is null or active_until >= now())
);

create policy "Admins can manage weather media"
on public.weather_media for all to authenticated
using (public.is_site_admin())
with check (public.is_site_admin());

create policy "Public can read active weather alerts"
on public.weather_alerts for select to anon, authenticated
using (
  is_published = true
  and (active_from is null or active_from <= now())
  and (active_until is null or active_until >= now())
);

create policy "Admins can manage weather alerts"
on public.weather_alerts for all to authenticated
using (public.is_site_admin())
with check (public.is_site_admin());

create policy "Admins can read audit logs"
on public.admin_audit_logs for select to authenticated
using (public.is_site_admin());

insert into storage.buckets (id, name, public)
values ('weather-media', 'weather-media', true)
on conflict (id) do update set public = excluded.public;

create policy "Public can view weather images"
on storage.objects for select to anon, authenticated
using (bucket_id = 'weather-media');

create policy "Admins can upload weather images"
on storage.objects for insert to authenticated
with check (bucket_id = 'weather-media' and public.is_site_admin());

create policy "Admins can update weather images"
on storage.objects for update to authenticated
using (bucket_id = 'weather-media' and public.is_site_admin())
with check (bucket_id = 'weather-media' and public.is_site_admin());

create policy "Admins can delete weather images"
on storage.objects for delete to authenticated
using (bucket_id = 'weather-media' and public.is_site_admin());

grant select, insert on public.site_comments to anon, authenticated;
grant update, delete, select, insert on public.site_comments to authenticated;
grant select on public.weather_media, public.weather_alerts to anon, authenticated;
grant insert, update, delete on public.weather_media, public.weather_alerts to authenticated;
grant select on public.site_admins, public.admin_audit_logs to authenticated;
