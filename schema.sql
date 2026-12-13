-- SAN VERANO ROLEPLAY — Supabase schema
-- Run in Supabase SQL Editor. Never put the service_role key in the website.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (char_length(username) between 3 and 24),
  email text,
  role text not null default 'member' check (role in ('member','admin')),
  profile_color text not null default '#8fa9bc' check (profile_color ~ '^#[0-9A-Fa-f]{6}$'),
  created_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=public
as $$
declare candidate text;
begin
  candidate := coalesce(nullif(trim(new.raw_user_meta_data->>'username'),''), split_part(new.email,'@',1));
  candidate := left(regexp_replace(candidate, '[^a-zA-Z0-9_ -]', '', 'g'),24);
  if char_length(candidate)<3 then candidate := 'Member_' || left(new.id::text,8); end if;
  insert into public.profiles(id,username,email)
  values(new.id,candidate,new.email)
  on conflict (id) do nothing;
  return new;
end; $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.current_profile_role()
returns text language sql stable security definer set search_path=public
as $$ select role from public.profiles where id=auth.uid(); $$;
revoke all on function public.current_profile_role() from public;
grant execute on function public.current_profile_role() to authenticated;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin'); $$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to authenticated;

create table if not exists public.discussions (
 id uuid primary key default gen_random_uuid(),
 author_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check(char_length(title) between 4 and 120),
 body text not null check(char_length(body) between 1 and 8000),
 category text not null check(category in ('General','Support','Announcements')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.replies (
 id uuid primary key default gen_random_uuid(),
 discussion_id uuid not null references public.discussions(id) on delete cascade,
 author_id uuid not null references public.profiles(id) on delete cascade,
 body text not null check(char_length(body) between 1 and 4000),
 created_at timestamptz not null default now()
);
create table if not exists public.rules (
 id uuid primary key default gen_random_uuid(),
 section text not null check(section in ('General Rules','State Rules','Crime Rules','RP Terms','Safe Zone Rules','Ghetto Rules','Other Rules')),
 position integer not null default 1 check(position between 1 and 999),
 text text not null check(char_length(text) between 1 and 1500),
 created_at timestamptz not null default now()
);
create table if not exists public.complaints (
 id uuid primary key default gen_random_uuid(),
 author_id uuid not null references public.profiles(id) on delete cascade,
 target_type text not null check(target_type in ('Player','Administrator','Community member')),
 subject text not null check(char_length(subject) between 1 and 100),
 description text not null check(char_length(description) between 20 and 5000),
 status text not null default 'open' check(status in ('open','under_review','resolved','dismissed')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.applications (
 id uuid primary key default gen_random_uuid(),
 author_id uuid not null references public.profiles(id) on delete cascade,
 application_type text not null check(application_type in ('leadership','company','gang')),
 payload jsonb not null,
 status text not null default 'pending' check(status in ('pending','approved','declined','more_info')),
 prefix text not null default 'CONSIDERATION PENDING',
 admin_note text,
 reviewed_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create index if not exists discussions_created_idx on public.discussions(created_at desc);
create index if not exists replies_discussion_idx on public.replies(discussion_id,created_at);
create index if not exists complaints_author_idx on public.complaints(author_id,created_at desc);
create index if not exists applications_author_idx on public.applications(author_id,created_at desc);

alter table public.profiles enable row level security;
alter table public.discussions enable row level security;
alter table public.replies enable row level security;
alter table public.rules enable row level security;
alter table public.complaints enable row level security;
alter table public.applications enable row level security;

-- Profiles: public directory fields; only owner can edit own profile; admins manage roles.
drop policy if exists "Profiles readable" on public.profiles;
create policy "Profiles readable" on public.profiles for select to anon,authenticated using (true);
drop policy if exists "Members update own profile" on public.profiles;
create policy "Members update own profile" on public.profiles for update to authenticated
using (id=auth.uid()) with check (id=auth.uid() and role=public.current_profile_role());
drop policy if exists "Admins update profiles" on public.profiles;
create policy "Admins update profiles" on public.profiles for update to authenticated
using (public.is_admin()) with check (public.is_admin());
-- No client insert/delete policy. Trigger creates profiles; admin promotion is restricted to admin policy.

-- Discussions are public; members create and edit/delete their own, admins moderate all.
drop policy if exists "Public read discussions" on public.discussions;
create policy "Public read discussions" on public.discussions for select to anon,authenticated using (true);
drop policy if exists "Authenticated create discussions" on public.discussions;
create policy "Authenticated create discussions" on public.discussions for insert to authenticated with check(author_id=auth.uid());
drop policy if exists "Owners or admins update discussions" on public.discussions;
create policy "Owners or admins update discussions" on public.discussions for update to authenticated using(author_id=auth.uid() or public.is_admin()) with check(author_id=auth.uid() or public.is_admin());
drop policy if exists "Owners or admins delete discussions" on public.discussions;
create policy "Owners or admins delete discussions" on public.discussions for delete to authenticated using(author_id=auth.uid() or public.is_admin());

drop policy if exists "Public read replies" on public.replies;
create policy "Public read replies" on public.replies for select to anon,authenticated using(true);
drop policy if exists "Authenticated create replies" on public.replies;
create policy "Authenticated create replies" on public.replies for insert to authenticated with check(author_id=auth.uid());
drop policy if exists "Owners or admins delete replies" on public.replies;
create policy "Owners or admins delete replies" on public.replies for delete to authenticated using(author_id=auth.uid() or public.is_admin());

drop policy if exists "Public read rules" on public.rules;
create policy "Public read rules" on public.rules for select to anon,authenticated using(true);
drop policy if exists "Admins insert rules" on public.rules;
create policy "Admins insert rules" on public.rules for insert to authenticated with check(public.is_admin());
drop policy if exists "Admins update rules" on public.rules;
create policy "Admins update rules" on public.rules for update to authenticated using(public.is_admin()) with check(public.is_admin());
drop policy if exists "Admins delete rules" on public.rules;
create policy "Admins delete rules" on public.rules for delete to authenticated using(public.is_admin());

drop policy if exists "Users read own complaints admins all" on public.complaints;
create policy "Users read own complaints admins all" on public.complaints for select to authenticated using(author_id=auth.uid() or public.is_admin());
drop policy if exists "Users submit own complaints" on public.complaints;
create policy "Users submit own complaints" on public.complaints for insert to authenticated with check(author_id=auth.uid());
drop policy if exists "Admins update complaints" on public.complaints;
create policy "Admins update complaints" on public.complaints for update to authenticated using(public.is_admin()) with check(public.is_admin());

drop policy if exists "Users read own applications admins all" on public.applications;
create policy "Users read own applications admins all" on public.applications for select to authenticated using(author_id=auth.uid() or public.is_admin());
drop policy if exists "Users submit own applications" on public.applications;
create policy "Users submit own applications" on public.applications for insert to authenticated with check(author_id=auth.uid() and status='pending' and prefix='CONSIDERATION PENDING');
drop policy if exists "Admins update applications" on public.applications;
create policy "Admins update applications" on public.applications for update to authenticated using(public.is_admin()) with check(public.is_admin());

grant usage on schema public to anon, authenticated;
grant select on public.discussions,public.replies,public.rules to anon,authenticated;
grant select,insert,update,delete on public.discussions to authenticated;
grant select,insert,delete on public.replies to authenticated;
grant select,insert,update,delete on public.rules to authenticated;
grant select,insert,update on public.complaints to authenticated;
grant select,insert,update on public.applications to authenticated;
-- Column-level grants keep email addresses private while exposing public profile fields.
revoke all on public.profiles from anon, authenticated;
grant select (id,username,role,profile_color,created_at) on public.profiles to anon, authenticated;
grant update (username,profile_color,role) on public.profiles to authenticated; -- RLS restricts role changes to admins.

-- IMPORTANT: first administrator bootstrap:
-- 1) Create and verify your own account through the site.
-- 2) In Supabase Dashboard > Authentication > Users, copy that user's UUID.
-- 3) Replace UUID below and run this ONE statement in SQL Editor.
-- This is an owner-controlled dashboard operation, not exposed to website visitors.
-- update public.profiles set role='admin' where id='PASTE-YOUR-AUTH-USER-UUID-HERE';
