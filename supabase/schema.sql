-- =====================================================================
-- The Fireflies — Supabase Postgres Schema, Realtime & Storage Setup
-- Run this in your Supabase Dashboard -> SQL Editor
-- =====================================================================

-- 1. Profiles (extends auth.users or standalone user table)
create table if not exists public.profiles (
  id text primary key,
  email text unique,
  password_hash text,
  password_salt text,
  username text not null,
  discriminator integer not null check (discriminator >= 1 and discriminator <= 9999),
  avatar_url text not null default '/avatars/avatar_grey.png',
  banner_url text default '',
  banner_color text default '#1e2b22',
  bio text default '',
  custom_status text default '',
  avatar_frame text default 'none',
  name_style text default 'gold-moss',
  badges text[] default '{}',
  status text not null default 'OFFLINE',
  premium boolean not null default false,
  premium_expiration timestamptz,
  locked boolean not null default false,
  verified boolean not null default false,
  created_at timestamptz not null default now(),
  unique (username, discriminator)
);

-- 2. Servers (Guilds)
create table if not exists public.guilds (
  id text primary key,
  name text not null,
  owner_id text not null references public.profiles(id) on delete cascade,
  icon_url text default '',
  description text default '',
  category text not null default 'Gaming',
  is_public boolean not null default true,
  boost_count integer not null default 0,
  boosted_by text[] default '{}',
  system_channel_id text,
  created_at timestamptz not null default now()
);

-- 3. Server Members
create table if not exists public.guild_members (
  id text primary key,
  guild_id text not null references public.guilds(id) on delete cascade,
  user_id text not null references public.profiles(id) on delete cascade,
  role_ids text[] default '{}',
  joined_at timestamptz not null default now(),
  unique (guild_id, user_id)
);

-- 4. Channels (TEXT & VOICE)
create table if not exists public.channels (
  id text primary key,
  guild_id text not null references public.guilds(id) on delete cascade,
  name text not null,
  type text not null check (type in ('TEXT', 'VOICE')) default 'TEXT',
  summary text default '',
  filter_profanity boolean not null default false,
  created_at timestamptz not null default now()
);

-- 5. Channel Messages
create table if not exists public.messages (
  id text primary key,
  channel_id text not null references public.channels(id) on delete cascade,
  author_id text not null references public.profiles(id) on delete cascade,
  content text not null default '',
  attachment_urls text[] default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz
);
create index if not exists idx_messages_channel_created on public.messages (channel_id, created_at desc);

-- 6. Direct Messages
create table if not exists public.dm_messages (
  id text primary key,
  sender_id text not null references public.profiles(id) on delete cascade,
  recipient_id text not null references public.profiles(id) on delete cascade,
  content text not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_dm_pair_created on public.dm_messages (sender_id, recipient_id, created_at asc);

-- 7. Friendships & Requests
create table if not exists public.friendships (
  id bigserial primary key,
  requester_id text not null references public.profiles(id) on delete cascade,
  addressee_id text not null references public.profiles(id) on delete cascade,
  status text not null check (status in ('PENDING', 'ACCEPTED')) default 'PENDING',
  created_at timestamptz not null default now(),
  unique (requester_id, addressee_id)
);

-- 8. Reports (Sent to Admin Panel for elira#0001)
create table if not exists public.reports (
  id text primary key,
  reporter_id text not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('USER', 'MESSAGE', 'SERVER')),
  target_id text not null,
  target_label text not null default '',
  reason text not null,
  details text default '',
  status text not null check (status in ('OPEN', 'RESOLVED', 'DISMISSED')) default 'OPEN',
  created_at timestamptz not null default now()
);
create index if not exists idx_reports_status_created on public.reports (status, created_at desc);

-- 8b. Roles, Invites & Custom Themes
create table if not exists public.roles (
  id text primary key,
  guild_id text not null references public.guilds(id) on delete cascade,
  name text not null,
  color text default '#99aab5',
  hoisted boolean not null default false,
  mentionable boolean not null default false,
  permissions integer not null default 0,
  position integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.invites (
  id text primary key,
  guild_id text not null references public.guilds(id) on delete cascade,
  inviter_id text not null references public.profiles(id) on delete cascade,
  uses integer not null default 0,
  max_uses integer,
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.themes (
  id text primary key,
  code text unique not null,
  name text not null,
  creator_id text not null references public.profiles(id) on delete cascade,
  styles text not null default '',
  icon_url text default '',
  is_featured boolean not null default false,
  created_at timestamptz not null default now()
);

-- 9. Enable Realtime for live chat, DMs, presence, and admin reports
alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.dm_messages;
alter publication supabase_realtime add table public.reports;
alter publication supabase_realtime add table public.profiles;

-- 10. Public Storage bucket for Avatars, Custom Banners & 25MB Fireflies+ Uploads
insert into storage.buckets (id, name, public)
values ('uploads', 'uploads', true)
on conflict (id) do nothing;

drop policy if exists "Public read uploads" on storage.objects;
create policy "Public read uploads"
  on storage.objects for select
  using (bucket_id = 'uploads');

drop policy if exists "Allow upload to uploads" on storage.objects;
create policy "Allow upload to uploads"
  on storage.objects for insert
  with check (bucket_id = 'uploads');

-- 11. Grant backend service_role full access to all tables & sequences
grant usage on schema public to service_role, anon, authenticated;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
