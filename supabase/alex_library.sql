-- Apply once in the project's SQL editor. Private per-account metadata only.
create table if not exists public.alex_library_backups (
  user_id uuid primary key references auth.users(id) on delete cascade,
  revision bigint not null default 1 check (revision > 0),
  payload jsonb not null check (jsonb_typeof(payload) = 'object' and octet_length(payload::text) <= 2500000),
  updated_at timestamptz not null default now()
);
alter table public.alex_library_backups enable row level security;
revoke all on public.alex_library_backups from anon, authenticated;
grant select on public.alex_library_backups to authenticated;
create policy "Read own AlexLMP backup" on public.alex_library_backups for select to authenticated using (auth.uid() = user_id);

-- Compare-and-swap prevents a second device overwriting a newer copy.
create or replace function public.alex_save_library(expected_owner uuid, expected_revision bigint, new_payload jsonb)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  next_revision bigint;
begin
  if uid is null or uid is distinct from expected_owner then raise exception 'Authentication required'; end if;
  if new_payload is null or jsonb_typeof(new_payload) <> 'object'
     or octet_length(new_payload::text) > 2500000 then
    raise exception 'Invalid backup';
  end if;
  if expected_revision is null then
    insert into public.alex_library_backups(user_id, payload)
      values(uid, new_payload) on conflict(user_id) do nothing returning revision into next_revision;
  else
    update public.alex_library_backups
      set payload = new_payload, revision = revision + 1, updated_at = now()
      where user_id = uid and revision = expected_revision returning revision into next_revision;
  end if;
  return coalesce(next_revision, -1);
end;
$$;
revoke all on function public.alex_save_library(uuid,bigint,jsonb) from public, anon;
grant execute on function public.alex_save_library(uuid,bigint,jsonb) to authenticated;
