-- =====================================================================
-- পাঁচবিবি ব্যাডমিন্টন টুর্নামেন্ট: Supabase স্কিমা (হার্ডেনড ও রি-রানেবল)
-- Supabase Dashboard → SQL Editor-এ পুরোটা পেস্ট করে Run করুন।
-- =====================================================================

-- 1) টুর্নামেন্টের সব ডেটা (config, teams, sponsors, schedule, live) এক সারিতে
create table if not exists public.tournament_state (
  id         int primary key default 1 check (id = 1),
  data       jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object'),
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
  id                 bigint generated always as identity primary key,
  team_name          text not null,
  player1            text not null,
  player2            text not null,
  phone              text not null,
  logo_url           text,
  social_url         text,
  payment_method     text,
  sender_number      text,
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

revoke execute on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- tournament_state: সবাই পড়বে, শুধু অ্যাডমিন লিখবে
drop policy if exists "state_public_read" on public.tournament_state;
create policy "state_public_read"
  on public.tournament_state for select
  to anon, authenticated
  using (true);

drop policy if exists "state_admin_update" on public.tournament_state;
create policy "state_admin_update"
  on public.tournament_state for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin() and jsonb_typeof(data) = 'object');

-- admins: কেউ সরাসরি পড়তে/লিখতে পারবে না (শুধু SQL Editor থেকে)
-- কোনো policy দেওয়া হয়নি, তাই অ্যাপ থেকে অ্যাক্সেস বন্ধ।

-- registrations: যে কেউ বৈধ নিবন্ধন জমা দিতে পারবে (পেমেন্ট স্ট্যাটাস সবসময় 'পেন্ডিং'),
-- কিন্তু শুধু অ্যাডমিন দেখতে ও মুছতে পারবে
drop policy if exists "reg_public_insert" on public.registrations;
create policy "reg_public_insert"
  on public.registrations for insert
  to anon, authenticated
  with check (
    length(trim(coalesce(team_name, ''))) between 1 and 120
    and length(trim(coalesce(phone, ''))) between 6 and 30
    and length(coalesce(player1, '')) <= 120
    and length(coalesce(player2, '')) <= 250
    and (sender_number is null or length(sender_number) <= 40)
    and (trx_id is null or length(trx_id) <= 80)
    and (
      logo_url is null
      or (
        length(logo_url) <= 300000
        and (
          logo_url ~ '^https?://'
          or logo_url ~ '^/'
          or logo_url ~ '^data:image/(jpeg|jpg|png|webp|gif);base64,'
        )
      )
    )
    and (
      payment_screenshot is null
      or (
        length(payment_screenshot) <= 450000
        and payment_screenshot ~ '^data:image/(jpeg|jpg|png|webp|gif);base64,'
      )
    )
    and (
      social_url is null
      or social_url = ''
      or (length(social_url) <= 300 and social_url ~ '^https?://')
    )
    and (
      public.is_admin()
      or coalesce(payment_status, 'পেন্ডিং') = 'পেন্ডিং'
    )
  );

drop policy if exists "reg_admin_read" on public.registrations;
create policy "reg_admin_read"
  on public.registrations for select
  to authenticated
  using (public.is_admin());

drop policy if exists "reg_admin_delete" on public.registrations;
create policy "reg_admin_delete"
  on public.registrations for delete
  to authenticated
  using (public.is_admin());

-- ---------------------------------------------------------------------
-- Realtime: স্কোর বদলালে দর্শকদের স্ক্রিনে সাথে সাথে আপডেট হবে (রি-রানেবল)
-- ---------------------------------------------------------------------
do $$
begin
  alter publication supabase_realtime add table public.tournament_state;
exception
  when duplicate_object then null;
end $$;

-- ---------------------------------------------------------------------
-- স্কোরার (Scorer) অ্যাকাউন্ট ও পাসওয়ার্ড কন্ট্রোল (bcrypt হ্যাশসহ)
-- ---------------------------------------------------------------------
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.scorers (
  id            bigint generated always as identity primary key,
  username      text not null unique,
  display_name  text not null default 'স্কোরার',
  password_hash text not null,
  is_active     boolean not null default true,
  created_at    timestamptz not null default now()
);

alter table public.scorers enable row level security;

drop policy if exists "scorers_admin_all" on public.scorers;
create policy "scorers_admin_all"
  on public.scorers for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- অ্যাডমিন সব স্কোরারের তালিকা দেখতে পারবে (password_hash কখনো ফেরত যাবে না)
create or replace function public.admin_list_scorers()
returns table (
  id           bigint,
  username     text,
  display_name text,
  is_active    boolean,
  created_at   timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'শুধু অ্যাডমিন অ্যাক্সেস করতে পারবেন';
  end if;
  return query
    select s.id, s.username, s.display_name, s.is_active, s.created_at
    from public.scorers s
    order by s.created_at desc;
end;
$$;

-- অ্যাডমিন নতুন স্কোরার তৈরি করবে (পাসওয়ার্ড bcrypt হ্যাশ হয়ে সংরক্ষিত হবে)
create or replace function public.admin_create_scorer(
  p_username     text,
  p_password     text,
  p_display_name text default 'স্কোরার'
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_user text := lower(trim(coalesce(p_username, '')));
  v_name text := left(trim(coalesce(p_display_name, 'স্কোরার')), 80);
  v_id   bigint;
begin
  if not public.is_admin() then
    raise exception 'শুধু অ্যাডমিন স্কোরার তৈরি করতে পারবেন';
  end if;
  if length(v_user) < 3 or length(v_user) > 60 then
    raise exception 'ইউজার আইডি কমপক্ষে ৩ অক্ষরের হতে হবে';
  end if;
  if v_user !~ '^[a-z0-9._@-]+$' then
    raise exception 'ইউজার আইডিতে শুধু ইংরেজি অক্ষর, সংখ্যা ও . _ @ - ব্যবহার করুন';
  end if;
  if length(coalesce(p_password, '')) < 6 or length(coalesce(p_password, '')) > 128 then
    raise exception 'পাসওয়ার্ড ৬ থেকে ১২৮ অক্ষরের মধ্যে হতে হবে';
  end if;
  if v_name = '' then v_name := v_user; end if;

  insert into public.scorers (username, display_name, password_hash, is_active)
  values (v_user, v_name, crypt(p_password, gen_salt('bf')), true)
  returning id into v_id;

  return jsonb_build_object('ok', true, 'id', v_id, 'username', v_user, 'display_name', v_name);
end;
$$;

-- অ্যাডমিন স্কোরারের নাম, পাসওয়ার্ড বা স্ট্যাটাস আপডেট করবে
create or replace function public.admin_update_scorer(
  p_id           bigint,
  p_display_name text default null,
  p_new_password text default null,
  p_is_active    boolean default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_admin() then
    raise exception 'শুধু অ্যাডমিন আপডেট করতে পারবেন';
  end if;
  if p_new_password is not null and p_new_password <> '' and (length(p_new_password) < 6 or length(p_new_password) > 128) then
    raise exception 'নতুন পাসওয়ার্ড ৬ থেকে ১২৮ অক্ষরের মধ্যে হতে হবে';
  end if;

  update public.scorers
  set
    display_name  = coalesce(nullif(left(trim(p_display_name), 80), ''), display_name),
    password_hash = case
                      when p_new_password is not null and p_new_password <> ''
                        then crypt(p_new_password, gen_salt('bf'))
                      else password_hash
                    end,
    is_active     = coalesce(p_is_active, is_active)
  where id = p_id;

  if not found then
    raise exception 'স্কোরার পাওয়া যায়নি';
  end if;

  return jsonb_build_object('ok', true);
end;
$$;

-- অ্যাডমিন স্কোরার মুছে ফেলবে
create or replace function public.admin_delete_scorer(p_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'শুধু অ্যাডমিন মুছতে পারবেন';
  end if;
  delete from public.scorers where id = p_id;
  return jsonb_build_object('ok', true);
end;
$$;

-- স্কোরার লগইন যাচাই (হ্যাশ ম্যাচ হলে শুধু সাধারণ তথ্য ফেরত দেয়)
create or replace function public.scorer_login_verify(
  p_username text,
  p_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_user text := lower(trim(coalesce(p_username, '')));
  v_row  public.scorers%rowtype;
begin
  if length(coalesce(p_password, '')) > 128 or length(v_user) > 60 then
    return jsonb_build_object('ok', false);
  end if;

  select * into v_row
  from public.scorers
  where username = v_user
    and is_active = true
  limit 1;

  if not found or v_row.password_hash <> crypt(coalesce(p_password, ''), v_row.password_hash) then
    return jsonb_build_object('ok', false);
  end if;

  return jsonb_build_object(
    'ok', true,
    'id', v_row.id,
    'username', v_row.username,
    'display_name', v_row.display_name
  );
end;
$$;

-- স্কোরার শুধু লাইভ স্কোর অংশ (data.live) আপডেট করতে পারবে — অন্য কোনো সেটিংস ছুঁতে পারবে না
create or replace function public.scorer_update_live(
  p_username text,
  p_password text,
  p_live     jsonb,
  p_teams    jsonb default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_user      text := lower(trim(coalesce(p_username, '')));
  v_row       public.scorers%rowtype;
  v_now       timestamptz := now();
  v_data      jsonb;
  v_safe_live jsonb := '{}'::jsonb;
  v_allowed   text[] := array[
    'teamAId', 'teamBId', 'scoreA', 'scoreB', 'setNo', 'serve',
    'meta', 'history', 'winner', 'displayMode',
    'upcomingTitle', 'upcomingDate', 'upcomingTime', 'upcomingNote', 'adSponsorIdx'
  ];
  v_key       text;
  v_next_pts  int;
begin
  if length(coalesce(p_password, '')) > 128 or length(v_user) > 60 then
    return jsonb_build_object('ok', false, 'error', 'স্কোরার অনুমতি নেই বা পাসওয়ার্ড ভুল');
  end if;

  select * into v_row
  from public.scorers
  where username = v_user
    and is_active = true
  limit 1;

  if not found or v_row.password_hash <> crypt(coalesce(p_password, ''), v_row.password_hash) then
    return jsonb_build_object('ok', false, 'error', 'স্কোরার অনুমতি নেই বা পাসওয়ার্ড ভুল');
  end if;

  if p_live is null or jsonb_typeof(p_live) <> 'object' then
    return jsonb_build_object('ok', false, 'error', 'অবৈধ লাইভ ডেটা');
  end if;

  if pg_column_size(p_live) > 65536 then
    return jsonb_build_object('ok', false, 'error', 'লাইভ ডেটা অনেক বড়');
  end if;

  foreach v_key in array v_allowed loop
    if p_live ? v_key then
      v_safe_live := jsonb_set(v_safe_live, array[v_key], p_live->v_key, true);
    end if;
  end loop;

  select data into v_data from public.tournament_state where id = 1 for update;
  v_data := jsonb_set(coalesce(v_data, '{}'::jsonb), '{live}', v_safe_live, true);

  if p_teams is not null and jsonb_typeof(p_teams) = 'object' and (v_data ? 'teams') and jsonb_typeof(v_data->'teams') = 'array' then
    if (p_teams->>'pts') ~ '^\d{1,3}$' then
      v_next_pts := (p_teams->>'pts')::int;
      if v_next_pts between 0 and 200 then
        -- সেট/ম্যাচ জয়ের ক্ষেত্রে শুধু সংশ্লিষ্ট দলের পয়েন্ট (+2, সর্বোচ্চ ±5 পরিবর্তন) আপডেট করার নিরাপদ অনুমতি
        v_data := jsonb_set(
          v_data,
          '{teams}',
          (
            select coalesce(jsonb_agg(
              case
                when (t->>'id') = (p_teams->>'id')
                  and abs(v_next_pts - coalesce(nullif(t->>'pts', '')::int, 0)) <= 5
                  then jsonb_set(t, '{pts}', to_jsonb(v_next_pts), true)
                else t
              end
            ), '[]'::jsonb)
            from jsonb_array_elements(v_data->'teams') as t
          ),
          true
        );
      end if;
    end if;
  end if;

  update public.tournament_state
  set data = v_data, updated_at = v_now
  where id = 1;

  return jsonb_build_object('ok', true, 'updated_at', v_now);
end;
$$;

-- অ্যাডমিন লাইভ স্কোর দ্রুত আপডেট করার হালকা RPC (পুরো বড় JSONB না পাঠিয়ে শুধু live + পয়েন্ট আপডেট)
create or replace function public.admin_update_live(
  p_live  jsonb,
  p_teams jsonb default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_now      timestamptz := now();
  v_data     jsonb;
  v_next_pts int;
begin
  if not public.is_admin() then
    raise exception 'শুধু অ্যাডমিন আপডেট করতে পারবেন';
  end if;
  if p_live is null or jsonb_typeof(p_live) <> 'object' then
    return jsonb_build_object('ok', false, 'error', 'অবৈধ লাইভ ডেটা');
  end if;
  if pg_column_size(p_live) > 65536 then
    return jsonb_build_object('ok', false, 'error', 'লাইভ ডেটা অনেক বড়');
  end if;

  select data into v_data from public.tournament_state where id = 1 for update;
  v_data := jsonb_set(coalesce(v_data, '{}'::jsonb), '{live}', p_live, true);

  if p_teams is not null and jsonb_typeof(p_teams) = 'object' and (v_data ? 'teams') and jsonb_typeof(v_data->'teams') = 'array' then
    if (p_teams->>'pts') ~ '^\d{1,3}$' then
      v_next_pts := (p_teams->>'pts')::int;
      if v_next_pts between 0 and 200 then
        v_data := jsonb_set(
          v_data,
          '{teams}',
          (
            select coalesce(jsonb_agg(
              case
                when (t->>'id') = (p_teams->>'id')
                  then jsonb_set(t, '{pts}', to_jsonb(v_next_pts), true)
                else t
              end
            ), '[]'::jsonb)
            from jsonb_array_elements(v_data->'teams') as t
          ),
          true
        );
      end if;
    end if;
  end if;

  update public.tournament_state
  set data = v_data, updated_at = v_now
  where id = 1;

  return jsonb_build_object('ok', true, 'updated_at', v_now);
end;
$$;

revoke execute on function public.admin_list_scorers() from public;
revoke execute on function public.admin_create_scorer(text, text, text) from public;
revoke execute on function public.admin_update_scorer(bigint, text, text, boolean) from public;
revoke execute on function public.admin_delete_scorer(bigint) from public;
revoke execute on function public.admin_update_live(jsonb, jsonb) from public;
revoke execute on function public.scorer_login_verify(text, text) from public;
revoke execute on function public.scorer_update_live(text, text, jsonb, jsonb) from public;

grant execute on function public.admin_list_scorers() to authenticated;
grant execute on function public.admin_create_scorer(text, text, text) to authenticated;
grant execute on function public.admin_update_scorer(bigint, text, text, boolean) to authenticated;
grant execute on function public.admin_delete_scorer(bigint) to authenticated;
grant execute on function public.admin_update_live(jsonb, jsonb) to authenticated;
grant execute on function public.scorer_login_verify(text, text) to anon, authenticated;
grant execute on function public.scorer_update_live(text, text, jsonb, jsonb) to anon, authenticated;

-- ---------------------------------------------------------------------
-- অ্যাডমিন যোগ করার নিয়ম (ডেপ্লয়ের পরে একবার):
--  1. Authentication → Users → "Add user" → "Create new user" দিয়ে ইমেইল ও পাসওয়ার্ড দিন
--     (Auto Confirm User টিক দিন)
--  2. তৈরি হওয়া ইউজারের UID কপি করে নিচের লাইনে বসিয়ে Run করুন:
--
--     insert into public.admins (user_id) values ('PASTE-USER-UID-HERE');
-- ---------------------------------------------------------------------
