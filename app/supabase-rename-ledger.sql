-- Run once in Supabase Dashboard > SQL Editor for an existing project.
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

revoke all on function public.rename_couple_ledger(uuid, text) from public, anon, authenticated;
grant execute on function public.rename_couple_ledger(uuid, text) to authenticated;
