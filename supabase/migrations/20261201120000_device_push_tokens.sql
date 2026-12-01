-- ---------------------------------------------------------------------------
-- Device push tokens: one row per device, owned by the account or the install
-- ---------------------------------------------------------------------------
-- A customer may be signed in (`user_id`) or ordering as a guest (`guest_id`,
-- the same `x-guest-id` capability the order policies use). A BEFORE trigger
-- derives that identity from the request, so a client cannot register a token
-- for somebody else's account or hand its own token to another guest. The same
-- trigger pins `token` and `created_at` on update: a rotated FCM token is a new
-- row, never a rewrite of the old device.

create table if not exists public.device_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade,
  guest_id text,
  token text not null,
  platform text not null
    check (platform in ('android', 'ios', 'web')),
  locale text not null default 'en'
    check (locale in ('en', 'fr')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint device_push_tokens_identity
    check (user_id is not null or guest_id is not null),
  constraint device_push_tokens_token_key unique (token),
  constraint device_push_tokens_token_length
    check (length(btrim(token)) between 16 and 4096)
);

create index if not exists device_push_tokens_user_idx
  on public.device_push_tokens (user_id)
  where user_id is not null;
create index if not exists device_push_tokens_guest_idx
  on public.device_push_tokens (guest_id)
  where guest_id is not null;

alter table public.device_push_tokens enable row level security;

-- The guest id of this request, callable from a policy.
create or replace function app_private.push_guest_id()
returns text
language sql
stable
security definer
set search_path = app_private, public, pg_catalog
as $$
  select nullif(btrim(
    case
      when nullif(current_setting('request.headers', true), '') is null then null
      else (current_setting('request.headers', true)::json ->> 'x-guest-id')
    end
  ), '');
$$;

revoke all on function app_private.push_guest_id() from public;
grant execute on function app_private.push_guest_id() to anon, authenticated;

create or replace function public.device_push_tokens_guard()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
  v_guest text := app_private.push_guest_id();
begin
  if tg_op = 'INSERT' then
    new.id := coalesce(new.id, gen_random_uuid());
    new.created_at := now();
  else
    -- One row per physical token: rotation registers a new token instead.
    new.id := old.id;
    new.token := old.token;
    new.created_at := old.created_at;
  end if;

  new.token := btrim(new.token);

  if v_uid is not null then
    new.user_id := v_uid;
    new.guest_id := null;
  else
    -- A guest keeps the install that registered the row, never a claimed one.
    new.user_id := null;
    if tg_op = 'UPDATE' then
      new.guest_id := old.guest_id;
    else
      new.guest_id := v_guest;
    end if;
  end if;

  if new.guest_id is null and new.user_id is null then
    raise exception 'a device token needs a signed-in account or a guest id'
      using errcode = '42501';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

revoke all on function public.device_push_tokens_guard()
  from public, anon, authenticated;

drop trigger if exists device_push_tokens_guard on public.device_push_tokens;
create trigger device_push_tokens_guard
  before insert or update on public.device_push_tokens
  for each row execute function public.device_push_tokens_guard();

-- Ownership is the whole policy: the account's own row, or the guest row of
-- this install. The trigger above already rewrote the columns, so these checks
-- also stop a forged `user_id`/`guest_id` on the way in.
drop policy if exists "device tokens: read own" on public.device_push_tokens;
create policy "device tokens: read own" on public.device_push_tokens
  for select to anon, authenticated
  using (
    (user_id is not null and user_id = auth.uid())
    or (user_id is null and guest_id is not null
        and guest_id = app_private.push_guest_id())
  );

drop policy if exists "device tokens: register own" on public.device_push_tokens;
create policy "device tokens: register own" on public.device_push_tokens
  for insert to anon, authenticated
  with check (
    (user_id is not null and user_id = auth.uid())
    or (user_id is null and guest_id is not null
        and guest_id = app_private.push_guest_id())
  );

drop policy if exists "device tokens: refresh own" on public.device_push_tokens;
create policy "device tokens: refresh own" on public.device_push_tokens
  for update to anon, authenticated
  using (
    (user_id is not null and user_id = auth.uid())
    or (user_id is null and guest_id is not null
        and guest_id = app_private.push_guest_id())
  )
  with check (
    (user_id is not null and user_id = auth.uid())
    or (user_id is null and guest_id is not null
        and guest_id = app_private.push_guest_id())
  );

drop policy if exists "device tokens: remove own" on public.device_push_tokens;
create policy "device tokens: remove own" on public.device_push_tokens
  for delete to anon, authenticated
  using (
    (user_id is not null and user_id = auth.uid())
    or (user_id is null and guest_id is not null
        and guest_id = app_private.push_guest_id())
  );

-- ---------------------------------------------------------------------------
-- Push deliveries: one row per order event, so a replayed webhook is silent
-- ---------------------------------------------------------------------------
-- Written only by the `send-push-notification` Edge Function with the service
-- role; RLS is on and grants nobody a policy.

create table if not exists public.push_deliveries (
  id bigserial primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  event text not null
    check (event in ('accepted', 'declined', 'picked_up', 'on_the_way', 'delivered')),
  sent integer not null default 0,
  failed integer not null default 0,
  created_at timestamptz not null default now(),
  constraint push_deliveries_event_key unique (order_id, event)
);

alter table public.push_deliveries enable row level security;
revoke all on table public.push_deliveries from public, anon, authenticated;

-- Astro-less HTTP from Postgres: pg_net queues the request outside the
-- transaction, so a slow or unconfigured Edge Function never blocks an order.
create extension if not exists pg_net;

create or replace function public.orders_push_notify()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_event text;
  v_net_schema text;
begin
  if tg_op <> 'UPDATE'
     or new.order_status is not distinct from old.order_status then
    return new;
  end if;

  v_event := case
    when new.order_status = 'confirmed' then 'accepted'
    when new.order_status = 'cancelled' and new.decline_code is not null then 'declined'
    when new.order_status = 'picked_up' then 'picked_up'
    when new.order_status in ('en_route', 'on_the_way', 'in_transit') then 'on_the_way'
    when new.order_status = 'delivered' then 'delivered'
    else null
  end;

  if v_event is null then
    return new;
  end if;

  -- `create extension pg_net` puts it in whichever schema is first on the
  -- search path, so ask the catalog instead of assuming `net`.
  select n.nspname
    into v_net_schema
    from pg_extension e
    join pg_namespace n on n.oid = e.extnamespace
   where e.extname = 'pg_net';

  -- Fire and forget: a failed dispatch is logged, never raised, so the depot's
  -- write still lands.
  if v_net_schema is not null then
    begin
      execute format(
        'select %I.http_post(url := $1, headers := $2, body := $3, timeout_milliseconds := 5000)',
        v_net_schema
      )
      using 'https://yqbamwkshtofusdnsowy.supabase.co/functions/v1/send-push-notification',
        jsonb_build_object('Content-Type', 'application/json'),
        jsonb_build_object('order_id', new.id, 'event', v_event);
    exception
      when others then
        raise warning 'push dispatch failed for %: %', new.id, sqlerrm;
    end;
  end if;

  return new;
end;
$$;

revoke all on function public.orders_push_notify()
  from public, anon, authenticated;

drop trigger if exists orders_push_notify on public.orders;
create trigger orders_push_notify
  after update on public.orders
  for each row execute function public.orders_push_notify();

notify pgrst, 'reload schema';
