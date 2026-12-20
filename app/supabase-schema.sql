-- Run once in Supabase Dashboard > SQL Editor.
-- The Flutter client uses only the publishable/anon key; RLS is mandatory.

create extension if not exists pgcrypto;

create table if not exists public.couple_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null default '',
  name text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.couple_ledgers (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 40),
  invite_code text not null unique,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.couple_ledger_members (
  ledger_id uuid not null references public.couple_ledgers(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (ledger_id, user_id),
  unique (user_id)
);

create table if not exists public.couple_entries (
  id uuid primary key default gen_random_uuid(),
  ledger_id uuid not null references public.couple_ledgers(id),
  type text not null check (type in ('expense', 'income')),
  title text not null check (char_length(title) between 1 and 100),
  amount integer not null check (amount > 0 and amount <= 100000000),
  category text not null default '其他' check (char_length(category) <= 24),
  payer_id uuid not null references auth.users(id),
  date date not null,
  note text not null default '' check (char_length(note) <= 300),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_by uuid not null references auth.users(id),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists couple_entries_by_ledger_date on public.couple_entries(ledger_id, date desc, created_at desc);

create table if not exists public.couple_audit_log (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references public.couple_entries(id) on delete cascade,
  ledger_id uuid not null references public.couple_ledgers(id),
  actor_id uuid not null references auth.users(id),
  action text not null check (action in ('create', 'update', 'delete', 'restore')),
  before_data jsonb,
  after_data jsonb,
  created_at timestamptz not null default now()
);
create index if not exists couple_audit_by_entry_time on public.couple_audit_log(entry_id, created_at desc);

create or replace function public.is_couple_member(target_ledger uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select exists (select 1 from public.couple_ledger_members where ledger_id = target_ledger and user_id = auth.uid()) $$;

create or replace function public.can_view_couple_profile(target_user uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp
as $$ select target_user = auth.uid() or exists (
  select 1 from public.couple_ledger_members a
  join public.couple_ledger_members b on a.ledger_id = b.ledger_id
  where a.user_id = auth.uid() and b.user_id = target_user
) $$;

create or replace function public.create_couple_profile()
returns trigger language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  insert into public.couple_profiles(id, email, name)
  values (new.id, coalesce(new.email, ''), coalesce(new.raw_user_meta_data->>'name', split_part(coalesce(new.email, ''), '@', 1)))
  on conflict (id) do update set email = excluded.email;
  return new;
end;
$$;
drop trigger if exists couple_profile_after_signup on auth.users;
create trigger couple_profile_after_signup after insert on auth.users for each row execute function public.create_couple_profile();

create or replace function public.create_couple_ledger(ledger_name text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp
as $$
declare new_ledger public.couple_ledgers;
begin
  if auth.uid() is null then raise exception 'Please sign in'; end if;
  if exists (select 1 from public.couple_ledger_members where user_id = auth.uid()) then raise exception 'You already belong to a ledger'; end if;
  insert into public.couple_ledgers(name, invite_code, created_by)
  values (left(coalesce(nullif(trim(ledger_name), ''), '我们的小账本'), 40), upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), auth.uid())
  returning * into new_ledger;
  insert into public.couple_ledger_members(ledger_id, user_id) values (new_ledger.id, auth.uid());
  return jsonb_build_object('id', new_ledger.id, 'name', new_ledger.name, 'invite_code', new_ledger.invite_code);
end;
$$;

create or replace function public.rename_couple_ledger(p_ledger_id uuid, p_ledger_name text)
returns void language plpgsql security definer set search_path = public, pg_temp
as $$
declare clean_name text := trim(coalesce(p_ledger_name, ''));
begin
  if auth.uid() is null then raise exception 'Please sign in'; end if;
  if not public.is_couple_member(p_ledger_id) then raise exception 'Not a ledger member'; end if;
  if char_length(clean_name) not between 1 and 40 then
    raise exception 'Ledger name must be between 1 and 40 characters';
  end if;
  update public.couple_ledgers set name = clean_name where id = p_ledger_id;
end;
$$;

create or replace function public.join_couple_ledger(invite text)
returns void language plpgsql security definer set search_path = public, pg_temp
as $$
declare target public.couple_ledgers;
begin
  if auth.uid() is null then raise exception 'Please sign in'; end if;
  if exists (select 1 from public.couple_ledger_members where user_id = auth.uid()) then raise exception 'You already belong to a ledger'; end if;
  select * into target from public.couple_ledgers where invite_code = upper(regexp_replace(coalesce(invite, ''), '\s', '', 'g')) for update;
  if target.id is null then raise exception 'Invalid invite code'; end if;
  if (select count(*) from public.couple_ledger_members where ledger_id = target.id) >= 2 then raise exception 'This ledger is full'; end if;
  insert into public.couple_ledger_members(ledger_id, user_id) values (target.id, auth.uid());
end;
$$;

create or replace function public.get_my_couple_ledger()
returns jsonb language sql stable security definer set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'ledger', jsonb_build_object('id', l.id, 'name', l.name, 'invite_code', l.invite_code),
    'members', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'email', p.email) order by m.joined_at)
      from public.couple_ledger_members m join public.couple_profiles p on p.id = m.user_id where m.ledger_id = l.id), '[]'::jsonb)
  )
  from public.couple_ledgers l join public.couple_ledger_members m on m.ledger_id = l.id
  where m.user_id = auth.uid() limit 1
$$;

create or replace function public.protect_couple_entry()
returns trigger language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then raise exception 'Please sign in'; end if;
  if tg_op = 'INSERT' then
    if not public.is_couple_member(new.ledger_id) then raise exception '无权写入此账本'; end if;
    if not exists (select 1 from public.couple_ledger_members where ledger_id = new.ledger_id and user_id = new.payer_id) then raise exception 'Payer must be a ledger member'; end if;
    new.created_by := auth.uid(); new.updated_by := auth.uid();
    return new;
  end if;
  if new.ledger_id <> old.ledger_id or new.created_by <> old.created_by then raise exception 'Entry ownership cannot be changed'; end if;
    if not exists (select 1 from public.couple_ledger_members where ledger_id = new.ledger_id and user_id = new.payer_id) then raise exception 'Payer must be a ledger member'; end if;
  new.updated_by := auth.uid(); new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists couple_entry_audit_trigger on public.couple_entries;
drop trigger if exists couple_entry_protect_trigger on public.couple_entries;
create trigger couple_entry_protect_trigger before insert or update on public.couple_entries for each row execute function public.protect_couple_entry();

create or replace function public.audit_couple_entry()
returns trigger language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  insert into public.couple_audit_log(entry_id, ledger_id, actor_id, action, before_data, after_data)
  values (new.id, new.ledger_id, auth.uid(),
    case when tg_op = 'INSERT' then 'create'
         when old.deleted_at is null and new.deleted_at is not null then 'delete'
         when old.deleted_at is not null and new.deleted_at is null then 'restore' else 'update' end,
    case when tg_op = 'INSERT' then null else to_jsonb(old) end, to_jsonb(new));
  return new;
end;
$$;
drop trigger if exists couple_entry_audit_after_trigger on public.couple_entries;
create trigger couple_entry_audit_after_trigger after insert or update on public.couple_entries for each row execute function public.audit_couple_entry();

alter table public.couple_profiles enable row level security;
alter table public.couple_ledgers enable row level security;
alter table public.couple_ledger_members enable row level security;
alter table public.couple_entries enable row level security;
alter table public.couple_audit_log enable row level security;

drop policy if exists couple_profiles_read on public.couple_profiles;
create policy couple_profiles_read on public.couple_profiles for select to authenticated using (public.can_view_couple_profile(id));
drop policy if exists couple_profiles_update_self on public.couple_profiles;
create policy couple_profiles_update_self on public.couple_profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists couple_ledgers_read on public.couple_ledgers;
create policy couple_ledgers_read on public.couple_ledgers for select to authenticated using (public.is_couple_member(id));
drop policy if exists couple_members_read on public.couple_ledger_members;
create policy couple_members_read on public.couple_ledger_members for select to authenticated using (public.is_couple_member(ledger_id));

drop policy if exists couple_entries_read on public.couple_entries;
create policy couple_entries_read on public.couple_entries for select to authenticated using (public.is_couple_member(ledger_id));
drop policy if exists couple_entries_insert on public.couple_entries;
create policy couple_entries_insert on public.couple_entries for insert to authenticated with check (public.is_couple_member(ledger_id) and created_by = auth.uid() and updated_by = auth.uid());
drop policy if exists couple_entries_update on public.couple_entries;
create policy couple_entries_update on public.couple_entries for update to authenticated using (public.is_couple_member(ledger_id)) with check (public.is_couple_member(ledger_id));
-- Deletion is a soft delete: the client sets deleted_at. Hard delete would also erase audit history.
drop policy if exists couple_entries_delete on public.couple_entries;

drop policy if exists couple_audit_read on public.couple_audit_log;
create policy couple_audit_read on public.couple_audit_log for select to authenticated using (public.is_couple_member(ledger_id));

revoke all on public.couple_profiles, public.couple_ledgers, public.couple_ledger_members, public.couple_entries, public.couple_audit_log from public, anon, authenticated;
grant select, update on public.couple_profiles to authenticated;
grant select on public.couple_ledgers, public.couple_ledger_members to authenticated;
grant select, insert, update on public.couple_entries to authenticated;
grant select on public.couple_audit_log to authenticated;

revoke all on function public.create_couple_ledger(text) from public, anon, authenticated;
revoke all on function public.rename_couple_ledger(uuid, text) from public, anon, authenticated;
revoke all on function public.join_couple_ledger(text) from public, anon, authenticated;
revoke all on function public.get_my_couple_ledger() from public, anon, authenticated;
revoke all on function public.is_couple_member(uuid) from public, anon, authenticated;
revoke all on function public.can_view_couple_profile(uuid) from public, anon, authenticated;
grant execute on function public.create_couple_ledger(text) to authenticated;
grant execute on function public.rename_couple_ledger(uuid, text) to authenticated;
grant execute on function public.join_couple_ledger(text) to authenticated;
grant execute on function public.get_my_couple_ledger() to authenticated;
grant execute on function public.is_couple_member(uuid) to authenticated;
grant execute on function public.can_view_couple_profile(uuid) to authenticated;
