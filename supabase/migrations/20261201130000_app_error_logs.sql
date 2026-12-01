-- ---------------------------------------------------------------------------
-- App error logs: client crashes and critical server failures, kept small
-- ---------------------------------------------------------------------------
-- The app writes one row per uncaught error (after its own sanitizing pass).
-- The trigger below is the safety net: it attaches the caller's identity from
-- the request, strips phone numbers, e-mails and tokens again, clamps every
-- field and silently drops more than 30 rows a minute from one identity. No
-- client can read the table; admins read it through RLS.

create table if not exists public.app_error_logs (
  id bigserial primary key,
  user_id uuid references auth.users(id) on delete set null,
  guest_id text,
  message text not null,
  stack text,
  platform text not null default 'unknown'
    check (platform in ('android', 'ios', 'web', 'windows', 'macos',
                        'linux', 'edge', 'unknown')),
  app_version text,
  context text,
  created_at timestamptz not null default now()
);

create index if not exists app_error_logs_created_idx
  on public.app_error_logs (created_at desc);
create index if not exists app_error_logs_user_idx
  on public.app_error_logs (user_id, created_at desc);

alter table public.app_error_logs enable row level security;

create or replace function public.app_error_logs_guard()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
  v_guest text := app_private.push_guest_id();
  v_recent integer;
begin
  new.user_id := v_uid;
  new.guest_id := case when v_uid is null then v_guest else null end;

  -- Sanitized again here so a modified client cannot leak contact details.
  new.message := regexp_replace(
    coalesce(new.message, ''),
    '(\+?237)?[[:space:].-]?[26]([[:space:].-]?[0-9]){8}',
    '[phone]',
    'g'
  );
  new.message := regexp_replace(
    new.message,
    '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
    '[email]',
    'g'
  );
  new.message := regexp_replace(
    new.message,
    'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]*',
    '[token]',
    'g'
  );

  new.stack := regexp_replace(
    coalesce(new.stack, ''),
    'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]*',
    '[token]',
    'g'
  );

  new.message := left(nullif(btrim(new.message), ''), 1000);
  if new.message is null then
    return null;
  end if;
  new.stack := left(new.stack, 4000);
  new.platform := coalesce(nullif(btrim(new.platform), ''), 'unknown');
  if new.platform not in ('android', 'ios', 'web', 'windows', 'macos',
                          'linux', 'edge', 'unknown') then
    new.platform := 'unknown';
  end if;
  new.app_version := left(new.app_version, 40);
  new.context := left(new.context, 80);
  new.created_at := now();

  -- A crash loop should not become a database flood. Service-role inserts
  -- (the Edge Functions) have no identity and are not rate-limited.
  if v_uid is not null then
    select count(*) into v_recent
      from public.app_error_logs
     where user_id = v_uid
       and created_at > now() - interval '1 minute';
    if v_recent >= 30 then
      return null;
    end if;
  elsif new.guest_id is not null then
    select count(*) into v_recent
      from public.app_error_logs
     where guest_id = new.guest_id
       and created_at > now() - interval '1 minute';
    if v_recent >= 30 then
      return null;
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.app_error_logs_guard()
  from public, anon, authenticated;

drop trigger if exists app_error_logs_guard on public.app_error_logs;
create trigger app_error_logs_guard
  before insert on public.app_error_logs
  for each row execute function public.app_error_logs_guard();

drop policy if exists "app errors: insert own" on public.app_error_logs;
create policy "app errors: insert own" on public.app_error_logs
  for insert to anon, authenticated
  with check (user_id is null or user_id = auth.uid());

drop policy if exists "app errors: admins read" on public.app_error_logs;
create policy "app errors: admins read" on public.app_error_logs
  for select to authenticated
  using (app_private.is_active_admin());

revoke all on table public.app_error_logs from public, anon, authenticated;
grant insert on table public.app_error_logs to anon, authenticated;
grant select on table public.app_error_logs to authenticated;
grant usage, select on sequence public.app_error_logs_id_seq
  to anon, authenticated;

notify pgrst, 'reload schema';
