-- =====================================================================
-- পাঁচবিবি ব্যাডমিন্টন টুর্নামেন্ট: Supabase স্কিমা
-- Supabase Dashboard → SQL Editor-এ পুরোটা পেস্ট করে Run করুন।
-- =====================================================================

-- 1) টুর্নামেন্টের সব ডেটা (config, teams, sponsors, schedule, live) এক সারিতে
create table if not exists public.tournament_state (
  id         int primary key default 1 check (id = 1),
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

-- প্রথম সারি তৈরি (একবারই থাকবে)
insert into public.tournament_state (id, data) values (1, '{}'::jsonb)
on conflict (id) do nothing;

-- 2) অ্যাডমিন তালিকা (auth.users-এর user id)
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

-- 3) দল নিবন্ধন
create table if not exists public.registrations (
  id             bigint generated always as identity primary key,
  team_name      text not null,
  player1        text not null,
  player2        text not null,
  phone          text not null,
  logo_url       text,
  social_url     text,
  payment_method text,
  sender_number  text,
  trx_id             text,
  payment_screenshot text,
  payment_status     text default 'পেন্ডিং',
  created_at         timestamptz not null default now()
);

-- পুরোনো টেবিলে পেমেন্ট কলাম যোগ করার জন্য (আগে থেকে থাকলে নিরাপদ)
alter table public.registrations add column if not exists payment_method     text;
alter table public.registrations add column if not exists sender_number      text;
alter table public.registrations add column if not exists trx_id             text;
alter table public.registrations add column if not exists payment_screenshot text;
alter table public.registrations add column if not exists payment_status     text default 'পেন্ডিং';

-- ---------------------------------------------------------------------
-- RLS (Row Level Security)
-- ---------------------------------------------------------------------
alter table public.tournament_state enable row level security;
alter table public.admins           enable row level security;
alter table public.registrations    enable row level security;

-- অ্যাডমিন কি না যাচাইয়ের ফাংশন (security definer: admins টেবিল সরাসরি খুলতে হয় না)
create or replace function public.is_admin()
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

-- tournament_state: সবাই পড়বে, শুধু অ্যাডমিন লিখবে
create policy "state_public_read"
  on public.tournament_state for select
  to anon, authenticated
  using (true);

create policy "state_admin_update"
  on public.tournament_state for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- admins: কেউ সরাসরি পড়তে/লিখতে পারবে না (শুধু SQL Editor থেকে)
-- কোনো policy দেওয়া হয়নি, তাই অ্যাপ থেকে অ্যাক্সেস বন্ধ।

-- registrations: যে কেউ নিবন্ধন জমা দিতে পারবে, কিন্তু কেউ পড়তে পারবে না
create policy "reg_public_insert"
  on public.registrations for insert
  to anon, authenticated
  with check (true);

create policy "reg_admin_read"
  on public.registrations for select
  to authenticated
  using (public.is_admin());

create policy "reg_admin_delete"
  on public.registrations for delete
  to authenticated
  using (public.is_admin());

-- ---------------------------------------------------------------------
-- Realtime: স্কোর বদলালে দর্শকদের স্ক্রিনে সাথে সাথে আপডেট হবে
-- ---------------------------------------------------------------------
alter publication supabase_realtime add table public.tournament_state;

-- ---------------------------------------------------------------------
-- অ্যাডমিন যোগ করার নিয়ম (ডেপ্লয়ের পরে একবার):
--  1. Authentication → Users → "Add user" → "Create new user" দিয়ে ইমেইল ও পাসওয়ার্ড দিন
--     (Auto Confirm User টিক দিন)
--  2. তৈরি হওয়া ইউজারের UID কপি করে নিচের লাইনে বসিয়ে Run করুন:
--
--     insert into public.admins (user_id) values ('PASTE-USER-UID-HERE');
-- ---------------------------------------------------------------------
