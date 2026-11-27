-- GazDirect backend baseline
--
-- Generated from the live project yqbamwkshtofusdnsowy (eu-central-1) on
-- 2026-11-27. It captures the current schema, guard triggers, RLS policies and
-- launch catalogue after the earlier incremental migrations. New environments
-- should run this single baseline; see ./README.md for the remote history and
-- for the two deliberate hardening differences.
--
-- The dispatch PIN seeded here is the documented launch PIN (2370). Rotate it
-- before the public launch:
--   update app_private.dispatch_settings
--      set pin_hash = extensions.crypt('<new-pin>', extensions.gen_salt('bf')),
--          updated_at = now();

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

create schema if not exists app_private;
revoke all on schema app_private from public;
revoke all on schema app_private from anon, authenticated;
-- RLS policies below call app_private.is_dispatch(), which needs schema lookup.
-- No table grants are given, so the private tables stay unreachable.
grant usage on schema app_private to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Catalogue
-- ---------------------------------------------------------------------------

create table public.gas_products (
  id uuid primary key default gen_random_uuid(),
  brand text not null,
  weight_kg numeric not null,
  refill_price_fcfa integer not null,
  new_cylinder_price_fcfa integer,
  accent_hex text not null,
  is_available boolean default true,
  sort_order integer not null default 100
);

create table public.delivery_zones (
  id uuid primary key default gen_random_uuid(),
  city text not null,
  neighborhood text not null,
  delivery_fee_fcfa integer not null,
  latitude double precision,
  longitude double precision
);

create table public.riders (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  phone text not null,
  bike_plate text not null,
  city text not null,
  is_online boolean default false,
  current_lat double precision,
  current_lng double precision,
  rating numeric not null default 4.9
);

create table public.shop_items (
  id uuid primary key default gen_random_uuid(),
  name_en text not null,
  name_fr text not null,
  category text not null default 'accessories'
    check (category in ('accessories', 'kitchen', 'household')),
  price_fcfa integer not null check (price_fcfa > 0),
  stock_qty integer not null default 0 check (stock_qty >= 0),
  is_available boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create unique index shop_items_name_en_key on public.shop_items (lower(name_en));
create index shop_items_sort_idx on public.shop_items (sort_order);

-- ---------------------------------------------------------------------------
-- Orders and payment intents
-- ---------------------------------------------------------------------------

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid references auth.users(id),
  customer_phone text not null default '',
  product_id uuid references public.gas_products(id),
  order_type text default 'refill',
  city text not null,
  neighborhood text not null,
  landmark_note text not null,
  delivery_lat double precision not null,
  delivery_lng double precision not null,
  subtotal_fcfa integer not null,
  delivery_fee_fcfa integer not null,
  total_fcfa integer not null,
  payment_method text not null
    check (payment_method in ('cash', 'cash_on_delivery', 'mtn_momo', 'orange_money')),
  payment_status text not null default 'pending'
    check (payment_status in ('pending', 'processing', 'paid', 'failed')),
  order_status text default 'confirming',
  rider_id uuid references public.riders(id),
  created_at timestamptz default now(),
  quantity integer not null default 1,
  guest_id text,
  accessory_items jsonb not null default '[]'::jsonb
    check (jsonb_typeof(accessory_items) = 'array')
);

create index orders_guest_id_created_at_idx
  on public.orders (guest_id, created_at desc)
  where guest_id is not null;

create table public.payment_intents (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  method text not null,
  phone text not null default '',
  provider text not null default 'mock',
  provider_ref text,
  status text not null default 'processing'
    check (status in ('processing', 'paid', 'failed')),
  error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index payment_intents_order_id_idx on public.payment_intents (order_id);
create index payment_intents_provider_ref_idx on public.payment_intents (provider_ref);

-- ---------------------------------------------------------------------------
-- Private dispatch state
-- ---------------------------------------------------------------------------

create table app_private.dispatch_settings (
  id boolean primary key default true,
  pin_hash text not null,
  updated_at timestamptz not null default now(),
  constraint dispatch_settings_singleton check (id)
);

create table app_private.dispatch_sessions (
  token uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '12 hours'
);

create index dispatch_sessions_expires_idx on app_private.dispatch_sessions (expires_at);

create table app_private.dispatch_attempts (
  id bigserial primary key,
  ip text,
  succeeded boolean not null default false,
  attempted_at timestamptz not null default now()
);

create index dispatch_attempts_ip_idx
  on app_private.dispatch_attempts (ip, attempted_at desc);

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function app_private.request_header(p_name text)
returns text
language plpgsql
stable
security definer
set search_path = app_private, public, pg_catalog
as $$
declare
  v_headers text := nullif(current_setting('request.headers', true), '');
begin
  if v_headers is null then
    return null;
  end if;
  return v_headers::json ->> p_name;
exception
  when others then
    return null;
end;
$$;

create or replace function app_private.is_dispatch()
returns boolean
language sql
stable
security definer
set search_path = app_private, public, pg_catalog
as $$
  select exists (
    select 1
    from app_private.dispatch_sessions s
    where s.expires_at > now()
      and app_private.request_header('x-dispatch-token') = s.token::text
  );
$$;

create or replace function app_private.order_status_rank(p_status text)
returns integer
language sql
immutable
as $$
  select case p_status
    when 'pending' then 0
    when 'confirming' then 1
    when 'confirmed' then 1
    when 'picked_up' then 2
    when 'on_the_way' then 3
    when 'in_transit' then 3
    when 'en_route' then 3
    when 'arrived' then 4
    when 'delivered' then 5
    else null
  end;
$$;

-- Prices every accessory line from the catalogue and snapshots its names.
create or replace function app_private.sanitize_accessory_items(p_items jsonb)
returns jsonb
language plpgsql
security definer
set search_path = app_private, public, pg_catalog
as $$
declare
  v_line jsonb;
  v_out jsonb := '[]'::jsonb;
  v_id uuid;
  v_qty integer;
  v_item public.shop_items;
  v_seen uuid[] := '{}';
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    return '[]'::jsonb;
  end if;

  for v_line in select * from jsonb_array_elements(p_items) loop
    v_id := nullif(v_line->>'item_id', '')::uuid;
    v_qty := coalesce((v_line->>'quantity')::integer, 0);
    if v_id is null or v_qty <= 0 or v_id = any(v_seen) then
      continue;
    end if;

    select * into v_item from public.shop_items s where s.id = v_id;
    if not found then
      raise exception 'unknown shop item' using errcode = '22000';
    end if;
    if not v_item.is_available then
      raise exception 'shop item unavailable: %', v_item.name_en using errcode = '22000';
    end if;

    v_seen := v_seen || v_id;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'item_id', v_item.id,
      'name_en', v_item.name_en,
      'name_fr', v_item.name_fr,
      'category', v_item.category,
      'unit_price_fcfa', v_item.price_fcfa,
      'quantity', v_qty,
      'total_fcfa', v_item.price_fcfa * v_qty
    ));
  end loop;

  return v_out;
end;
$$;

-- ---------------------------------------------------------------------------
-- Dispatch auth
-- ---------------------------------------------------------------------------

create or replace function public.dispatch_login(p_pin text)
returns jsonb
language plpgsql
security definer
set search_path = app_private, public, extensions, pg_catalog
as $$
declare
  v_hash text;
  v_ip text := coalesce(app_private.request_header('x-forwarded-for'), 'unknown');
  v_failures int;
  v_token uuid;
begin
  delete from app_private.dispatch_sessions where expires_at <= now();
  delete from app_private.dispatch_attempts where attempted_at < now() - interval '1 day';

  select count(*) into v_failures
  from app_private.dispatch_attempts a
  where a.ip = v_ip and not a.succeeded and a.attempted_at > now() - interval '10 minutes';

  if v_failures >= 8 then
    raise exception 'dispatch locked - too many attempts' using errcode = '28000';
  end if;

  select pin_hash into v_hash from app_private.dispatch_settings where id;
  if v_hash is null or p_pin is null or p_pin = ''
     or extensions.crypt(p_pin, v_hash) is distinct from v_hash then
    insert into app_private.dispatch_attempts (ip, succeeded) values (v_ip, false);
    raise exception 'invalid dispatch pin' using errcode = '28000';
  end if;

  insert into app_private.dispatch_attempts (ip, succeeded) values (v_ip, true);
  insert into app_private.dispatch_sessions default values returning token into v_token;

  return jsonb_build_object('token', v_token, 'expires_in', 43200);
end;
$$;

create or replace function public.dispatch_logout()
returns void
language plpgsql
security definer
set search_path = app_private, public, pg_catalog
as $$
declare
  v_token text := app_private.request_header('x-dispatch-token');
begin
  if v_token is null then
    return;
  end if;
  delete from app_private.dispatch_sessions where token::text = v_token;
end;
$$;

-- ---------------------------------------------------------------------------
-- Order guards
-- ---------------------------------------------------------------------------

-- Server-side prices, delivery fee, totals and accessory snapshots.
create or replace function public.orders_guard_insert()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_price integer := 0;
  v_fee integer;
  v_accessory_total integer := 0;
  v_is_client boolean := coalesce(auth.role(), '') in ('anon', 'authenticated');
begin
  if new.product_id is not null then
    select p.refill_price_fcfa into v_price
      from public.gas_products p
     where p.id = new.product_id;

    if v_price is null then
      raise exception 'unknown gas product' using errcode = '22000';
    end if;
  end if;

  select z.delivery_fee_fcfa into v_fee
    from public.delivery_zones z
   where z.neighborhood = new.neighborhood
   order by (z.city = new.city) desc, z.delivery_fee_fcfa asc
   limit 1;

  new.accessory_items := app_private.sanitize_accessory_items(new.accessory_items);

  select coalesce(sum((line->>'total_fcfa')::integer), 0)
    into v_accessory_total
    from jsonb_array_elements(new.accessory_items) as line;

  if new.product_id is null then
    if v_accessory_total <= 0 then
      raise exception 'order needs a cylinder refill or an accessory' using errcode = '22000';
    end if;
    new.quantity := 0;
  else
    new.quantity := greatest(coalesce(new.quantity, 1), 1);
  end if;

  new.subtotal_fcfa := v_price * new.quantity + v_accessory_total;
  new.delivery_fee_fcfa := coalesce(v_fee, 0);
  new.total_fcfa := new.subtotal_fcfa + new.delivery_fee_fcfa;
  new.order_type := case when new.product_id is null then 'accessories' else 'refill' end;

  if v_is_client then
    new.payment_status := 'pending';
  end if;

  return new;
end;
$$;

-- Atomic stock decrement; two buyers of the last unit serialize on the row.
create or replace function public.orders_apply_stock()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_line jsonb;
begin
  for v_line in select * from jsonb_array_elements(new.accessory_items) loop
    update public.shop_items s
       set stock_qty = s.stock_qty - (v_line->>'quantity')::integer
     where s.id = (v_line->>'item_id')::uuid
       and s.stock_qty >= (v_line->>'quantity')::integer;

    if not found then
      raise exception 'insufficient stock for %', coalesce(v_line->>'name_en', 'accessory')
        using errcode = '22000';
    end if;
  end loop;

  return new;
end;
$$;

create or replace function public.orders_restock_cancelled()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_line jsonb;
begin
  if new.order_status is distinct from 'cancelled'
     or old.order_status is not distinct from 'cancelled' then
    return new;
  end if;

  for v_line in select * from jsonb_array_elements(new.accessory_items) loop
    update public.shop_items s
       set stock_qty = s.stock_qty + (v_line->>'quantity')::integer
     where s.id = (v_line->>'item_id')::uuid;
  end loop;

  return new;
end;
$$;

-- Clients may only move the status forward one step (or cancel).
create or replace function public.orders_enforce_flow()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_old_rank integer := app_private.order_status_rank(old.order_status);
  v_new_rank integer := app_private.order_status_rank(new.order_status);
begin
  if current_user not in ('anon', 'authenticated')
     and coalesce(auth.role(), '') not in ('anon', 'authenticated') then
    return new;
  end if;

  new.id := old.id;
  new.customer_id := old.customer_id;
  new.guest_id := old.guest_id;
  new.product_id := old.product_id;
  new.order_type := old.order_type;
  new.quantity := old.quantity;
  new.accessory_items := old.accessory_items;
  new.city := old.city;
  new.neighborhood := old.neighborhood;
  new.landmark_note := old.landmark_note;
  new.delivery_lat := old.delivery_lat;
  new.delivery_lng := old.delivery_lng;
  new.subtotal_fcfa := old.subtotal_fcfa;
  new.delivery_fee_fcfa := old.delivery_fee_fcfa;
  new.total_fcfa := old.total_fcfa;
  new.payment_method := old.payment_method;
  new.payment_status := old.payment_status;
  new.customer_phone := old.customer_phone;
  new.created_at := old.created_at;

  if new.order_status is not distinct from old.order_status then
    return new;
  end if;

  if new.order_status = 'cancelled' then
    if old.order_status = 'delivered' then
      raise exception 'delivered orders cannot be cancelled' using errcode = '22000';
    end if;
    return new;
  end if;

  if v_old_rank is null or v_new_rank is null or v_new_rank <> v_old_rank + 1 then
    raise exception 'invalid order status transition: % -> %', old.order_status, new.order_status
      using errcode = '22000';
  end if;

  return new;
end;
$$;

create or replace function public.orders_guard_payment()
returns trigger
language plpgsql
as $$
begin
  if new.payment_status is not distinct from old.payment_status then
    return new;
  end if;

  if old.payment_status = 'paid' then
    raise exception 'paid orders cannot be moved back to %',
      new.payment_status using errcode = '22000';
  end if;

  if not (
    (old.payment_status in ('pending', 'failed') and new.payment_status = 'processing')
    or (old.payment_status = 'processing' and new.payment_status in ('paid', 'failed'))
  ) then
    raise exception 'invalid payment status transition: % -> %',
      old.payment_status, new.payment_status using errcode = '22000';
  end if;

  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Realtime fan-out (public, unguessable capability topics)
-- ---------------------------------------------------------------------------

create or replace function public.orders_broadcast()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_rider jsonb;
begin
  if tg_op = 'UPDATE'
     and new.order_status is not distinct from old.order_status
     and new.rider_id is not distinct from old.rider_id
     and new.payment_status is not distinct from old.payment_status then
    return new;
  end if;

  if new.rider_id is not null then
    select jsonb_build_object(
      'id', r.id,
      'name', r.full_name,
      'bike_plate', r.bike_plate,
      'phone', r.phone,
      'rating', r.rating,
      'latitude', r.current_lat,
      'longitude', r.current_lng,
      'is_online', r.is_online
    ) into v_rider
    from public.riders r
    where r.id = new.rider_id;
  end if;

  perform realtime.send(
    jsonb_build_object(
      'order_id', new.id,
      'status', new.order_status,
      'rider_id', new.rider_id,
      'rider', v_rider,
      'payment_status', new.payment_status,
      'payment_method', new.payment_method,
      'total_fcfa', new.total_fcfa,
      'changed_at', now()
    ),
    'order_changed',
    'order:' || new.id::text,
    false
  );

  if tg_op = 'INSERT' then
    perform realtime.send(
      jsonb_build_object(
        'order_id', new.id,
        'city', new.city,
        'neighborhood', new.neighborhood,
        'status', new.order_status,
        'payment_status', new.payment_status,
        'total_fcfa', new.total_fcfa,
        'created_at', new.created_at
      ),
      'dispatch_order',
      'dispatch',
      false
    );
  end if;

  return new;
end;
$$;

create or replace function public.riders_broadcast()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
begin
  if tg_op = 'UPDATE'
     and new.current_lat is not distinct from old.current_lat
     and new.current_lng is not distinct from old.current_lng
     and new.is_online is not distinct from old.is_online then
    return new;
  end if;

  perform realtime.send(
    jsonb_build_object(
      'rider_id', new.id,
      'latitude', coalesce(new.current_lat, old.current_lat),
      'longitude', coalesce(new.current_lng, old.current_lng),
      'is_online', new.is_online,
      'changed_at', now()
    ),
    'rider_location',
    'rider:' || new.id::text,
    false
  );

  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Triggers
-- ---------------------------------------------------------------------------

create trigger orders_guard_insert
  before insert on public.orders
  for each row execute function public.orders_guard_insert();

create trigger orders_apply_stock
  after insert on public.orders
  for each row execute function public.orders_apply_stock();

create trigger orders_enforce_flow
  before update on public.orders
  for each row execute function public.orders_enforce_flow();

create trigger orders_guard_payment
  before update on public.orders
  for each row execute function public.orders_guard_payment();

create trigger orders_restock_cancelled
  after update on public.orders
  for each row execute function public.orders_restock_cancelled();

create trigger orders_broadcast
  after insert or update on public.orders
  for each row execute function public.orders_broadcast();

create trigger riders_broadcast
  after insert or update on public.riders
  for each row execute function public.riders_broadcast();

-- ---------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------

alter table public.gas_products enable row level security;
alter table public.delivery_zones enable row level security;
alter table public.riders enable row level security;
alter table public.orders enable row level security;
alter table public.shop_items enable row level security;
alter table public.payment_intents enable row level security;

create policy "catalog readable by everyone" on public.gas_products
  for select to anon, authenticated using (true);

create policy "zones readable by everyone" on public.delivery_zones
  for select to anon, authenticated using (true);

create policy "shop items readable by everyone" on public.shop_items
  for select to anon, authenticated using (is_available);

create policy "riders readable by everyone" on public.riders
  for select to anon, authenticated using (true);

create policy "guest owns order" on public.orders
  for select to anon, authenticated
  using (
    guest_id is not null
    and guest_id = nullif(current_setting('request.headers', true), '')::json->>'x-guest-id'
  );

create policy "guest can place own order" on public.orders
  for insert to anon, authenticated
  with check (
    customer_id is null
    and guest_id is not null
    and guest_id = nullif(current_setting('request.headers', true), '')::json->>'x-guest-id'
  );

create policy "dispatch can read every order" on public.orders
  for select to anon, authenticated
  using (app_private.is_dispatch());

create policy "dispatch can advance orders" on public.orders
  for update to anon, authenticated
  using (app_private.is_dispatch())
  with check (app_private.is_dispatch());

create policy "dispatch can move riders" on public.riders
  for update to anon, authenticated
  using (app_private.is_dispatch())
  with check (app_private.is_dispatch());

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------

grant select, insert, update, delete on
  public.gas_products,
  public.delivery_zones,
  public.riders,
  public.orders,
  public.shop_items
  to anon, authenticated;

grant all on public.payment_intents to service_role;
revoke all on public.payment_intents from anon, authenticated;

revoke all on function app_private.request_header(text) from public, anon, authenticated;
revoke all on function app_private.order_status_rank(text) from public, anon, authenticated;
revoke all on function app_private.sanitize_accessory_items(jsonb) from public, anon, authenticated;
grant execute on function app_private.is_dispatch() to anon, authenticated;

revoke all on function public.dispatch_login(text) from public;
revoke all on function public.dispatch_logout() from public;
grant execute on function public.dispatch_login(text) to anon, authenticated;
grant execute on function public.dispatch_logout() to anon, authenticated;

revoke all on function public.orders_guard_insert() from public, anon, authenticated;
revoke all on function public.orders_apply_stock() from public, anon, authenticated;
revoke all on function public.orders_restock_cancelled() from public, anon, authenticated;
revoke all on function public.orders_enforce_flow() from public, anon, authenticated;
revoke all on function public.orders_guard_payment() from public, anon, authenticated;
revoke all on function public.orders_broadcast() from public, anon, authenticated;
revoke all on function public.riders_broadcast() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Realtime publication (broadcast triggers above carry the actual events)
-- ---------------------------------------------------------------------------

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'orders'
    ) then
      alter publication supabase_realtime add table public.orders;
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'riders'
    ) then
      alter publication supabase_realtime add table public.riders;
    end if;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Launch catalogue and dispatch PIN
-- ---------------------------------------------------------------------------

insert into public.gas_products
  (id, brand, weight_kg, refill_price_fcfa, accent_hex, is_available, sort_order)
values
  ('11111111-1111-4111-8111-111111111101', 'Tradex', 12.5, 7900, '#1C6DD0', true, 1),
  ('11111111-1111-4111-8111-111111111102', 'SCTM', 12.5, 8000, '#B0202F', true, 2),
  ('11111111-1111-4111-8111-111111111103', 'Total', 12.5, 7900, '#E23A2E', true, 3),
  ('11111111-1111-4111-8111-111111111104', 'Tradex', 6, 4500, '#0E4C99', true, 4)
on conflict (id) do nothing;

insert into public.delivery_zones
  (id, city, neighborhood, delivery_fee_fcfa, latitude, longitude)
values
  ('22222222-2222-4222-8222-222222222201', 'Buea', 'Molyko', 800, 4.1480, 9.2930),
  ('22222222-2222-4222-8222-222222222202', 'Buea', 'Great Soppo', 1200, 4.1660, 9.2750),
  ('22222222-2222-4222-8222-222222222203', 'Buea', 'Mile 17', 1500, 4.1330, 9.2900),
  ('22222222-2222-4222-8222-222222222204', 'Buea', 'Bokwango', 1000, 4.1465, 9.2570),
  ('22222222-2222-4222-8222-222222222205', 'Limbe', 'Mile 4', 2500, 4.0230, 9.2078),
  ('22222222-2222-4222-8222-222222222206', 'Limbe', 'Down Beach', 3000, 4.0148, 9.2095),
  ('22222222-2222-4222-8222-222222222207', 'Limbe', 'Newtown', 2800, 4.0180, 9.1990),
  ('22222222-2222-4222-8222-222222222208', 'Limbe', 'Bota', 2200, 4.0290, 9.1830)
on conflict (id) do nothing;

insert into public.riders
  (id, full_name, phone, bike_plate, city, is_online, current_lat, current_lng, rating)
values
  ('33333333-3333-4333-8333-333333333301', 'Emmanuel N.', '+237677451821',
   'SW 451 BH', 'Buea', true, 4.152, 9.296, 4.9)
on conflict (id) do nothing;

insert into public.shop_items
  (id, name_en, name_fr, category, price_fcfa, stock_qty, is_available, sort_order)
values
  ('edc60453-80e2-4435-99c3-88727b7b25a3', 'Reinforced Gas Hose Pipe',
   'Tuyau de gaz renforcé', 'accessories', 1500, 40, true, 10),
  ('7a157d2f-83d0-4492-8f06-041973d89085', 'Regulator / Valve Head',
   'Détendeur / tête de valve', 'accessories', 2500, 25, true, 20),
  ('4a0e956e-b3ab-45db-99d1-888eef9a15c3', 'Hose Clamp Set',
   'Jeu de colliers de serrage', 'accessories', 500, 60, true, 30),
  ('59c85c3a-4615-42bd-a17b-3e1164ea3af2', 'Lighter / Igniter',
   'Allume-gaz', 'accessories', 300, 80, true, 40),
  ('07f2089d-410e-4532-afbb-5e885ec1b417', 'Gas Leak Test Spray',
   'Spray détecteur de fuite', 'accessories', 1200, 30, true, 50),
  ('a39cbc51-073a-4641-8787-efc87ed41fe9', 'Gas Stove Burner Head',
   'Brûleur de réchaud', 'kitchen', 3000, 18, true, 60),
  ('782d3c11-3d1a-489e-946a-48fed3b1c8de', 'Non-stick Frying Pan',
   'Poêle antiadhésive', 'kitchen', 4500, 15, true, 70),
  ('3be3e94f-cdec-43d0-a5ab-d48f4365138d', 'Electric Kettle 1.7 L',
   'Bouilloire électrique 1,7 L', 'kitchen', 7000, 12, true, 80),
  ('fa0f6ff5-36d4-4271-ac1d-8e8db99cde45', 'LED Bulb 9 W',
   'Ampoule LED 9 W', 'household', 1000, 50, true, 90),
  ('f7900431-c2b7-493c-9e44-67cd107ec9d4', 'Extension Cord 3 m',
   'Rallonge 3 m', 'household', 2000, 35, true, 100),
  ('ae9a40ab-85b1-498e-92f8-70fc6d7a8b3f', 'Laundry Basket',
   'Panier à linge', 'household', 2500, 20, true, 110)
on conflict (id) do nothing;

insert into app_private.dispatch_settings (id, pin_hash)
values (true, extensions.crypt('2370', extensions.gen_salt('bf')))
on conflict (id) do nothing;
