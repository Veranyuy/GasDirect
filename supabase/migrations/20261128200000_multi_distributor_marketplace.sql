-- Multi-distributor gas marketplace: Buea, Limbe, Douala and Yaoundé.
--
-- GazDirect stops being a single seller. Every catalogue row, delivery zone,
-- rider and order now belongs to a `public.distributors` row, and the platform
-- owner only approves distributors and watches the commission: deliveries are
-- the distributor's own operation.
--
-- The migration is additive and keeps every existing row working:
--   * four seeded, approved platform distributors (one per city) adopt the
--     current catalogue, zones, riders and orders;
--   * `orders.distributor_id` defaults to the Buea depot, so a client build
--     that predates the marketplace keeps placing orders;
--   * `orders_guard_insert` derives the distributor (and the city) from the
--     product or the explicit `distributor_id` and prices the delivery fee from
--     that same distributor's zone, so a client can never mix two depots in one
--     order.

-- ---------------------------------------------------------------------------
-- Distributors
-- ---------------------------------------------------------------------------

create table if not exists public.distributors (
  id uuid primary key default gen_random_uuid(),
  owner_user_id uuid unique references auth.users(id) on delete set null,
  business_name text not null,
  city text not null
    check (city in ('Buea', 'Limbe', 'Douala', 'Yaoundé')),
  neighborhood text,
  depot_address text,
  phone text not null,
  logo_url text,
  registration_number text,
  brands_carried text[] not null default '{}',
  approval_status text not null default 'pending'
    check (approval_status in ('pending', 'approved', 'rejected', 'suspended')),
  is_open boolean not null default true,
  rating numeric not null default 5.0 check (rating >= 0 and rating <= 5),
  commission_rate numeric not null default 0.05
    check (commission_rate >= 0 and commission_rate <= 0.5),
  created_at timestamptz not null default now()
);

create index if not exists distributors_city_approved_idx
  on public.distributors (city, approval_status);
create index if not exists distributors_owner_idx
  on public.distributors (owner_user_id);

comment on table public.distributors is
  'A verified local gas depot. Owners manage their own catalogue, zones, riders and orders; only the platform super admin sets approval_status and commission_rate.';
comment on column public.distributors.owner_user_id is
  'The signed-in account that applied to run this depot. Null for the seeded platform depots.';

-- Seeded platform depots. They own the pre-marketplace catalogue so no row is
-- orphaned, and they are the fallback for clients that do not send a distributor.
insert into public.distributors
  (id, owner_user_id, business_name, city, neighborhood, depot_address, phone,
   brands_carried, approval_status, is_open, rating, commission_rate)
values
  ('44444444-4444-4444-8444-444444444401', null, 'GazDirect Buea Depot',
   'Buea', 'Molyko', 'Molyko, opposite the University gate', '+237677451821',
   array['Tradex', 'Total', 'SCTM', 'Bocom'], 'approved', true, 4.9, 0.05),
  ('44444444-4444-4444-8444-444444444402', null, 'GazDirect Limbe Depot',
   'Limbe', 'Mile 4', 'Mile 4, beside the market', '+237677451822',
   array['Tradex', 'Total', 'SCTM', 'Bocom'], 'approved', true, 4.8, 0.05),
  ('44444444-4444-4444-8444-444444444403', null, 'GazDirect Douala Depot',
   'Douala', 'Akwa', 'Akwa, boulevard de la Liberté', '+237677451823',
   array['Tradex', 'Total', 'SCTM', 'Bocom'], 'approved', true, 4.7, 0.05),
  ('44444444-4444-4444-8444-444444444404', null, 'GazDirect Yaoundé Depot',
   'Yaoundé', 'Bastos', 'Bastos, near the Russian embassy', '+237677451824',
   array['Tradex', 'Total', 'SCTM', 'Bocom'], 'approved', true, 4.7, 0.05)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Tenant columns
-- ---------------------------------------------------------------------------

alter table public.gas_products
  add column if not exists distributor_id uuid references public.distributors(id);
alter table public.shop_items
  add column if not exists distributor_id uuid references public.distributors(id);
alter table public.delivery_zones
  add column if not exists distributor_id uuid references public.distributors(id);
alter table public.riders
  add column if not exists distributor_id uuid references public.distributors(id);
alter table public.orders
  add column if not exists distributor_id uuid references public.distributors(id);

-- Adopt the rows that existed before the marketplace.
update public.gas_products
   set distributor_id = '44444444-4444-4444-8444-444444444401'
 where distributor_id is null;

update public.shop_items
   set distributor_id = '44444444-4444-4444-8444-444444444401'
 where distributor_id is null;

update public.delivery_zones
   set distributor_id = case city
     when 'Limbe' then '44444444-4444-4444-8444-444444444402'::uuid
     when 'Douala' then '44444444-4444-4444-8444-444444444403'::uuid
     when 'Yaoundé' then '44444444-4444-4444-8444-444444444404'::uuid
     else '44444444-4444-4444-8444-444444444401'::uuid
   end
 where distributor_id is null;

update public.riders
   set distributor_id = case city
     when 'Limbe' then '44444444-4444-4444-8444-444444444402'::uuid
     when 'Douala' then '44444444-4444-4444-8444-444444444403'::uuid
     when 'Yaoundé' then '44444444-4444-4444-8444-444444444404'::uuid
     else '44444444-4444-4444-8444-444444444401'::uuid
   end
 where distributor_id is null;

update public.orders o
   set distributor_id = coalesce(
     (select p.distributor_id from public.gas_products p where p.id = o.product_id),
     case o.city
       when 'Limbe' then '44444444-4444-4444-8444-444444444402'::uuid
       when 'Douala' then '44444444-4444-4444-8444-444444444403'::uuid
       when 'Yaoundé' then '44444444-4444-4444-8444-444444444404'::uuid
       else '44444444-4444-4444-8444-444444444401'::uuid
     end
   )
 where o.distributor_id is null;

-- Defaults keep older client builds (and the admin panel editors) working: a
-- row without a distributor lands in the Buea depot.
alter table public.gas_products
  alter column distributor_id set default '44444444-4444-4444-8444-444444444401';
alter table public.shop_items
  alter column distributor_id set default '44444444-4444-4444-8444-444444444401';
alter table public.delivery_zones
  alter column distributor_id set default '44444444-4444-4444-8444-444444444401';
alter table public.orders
  alter column distributor_id set default '44444444-4444-4444-8444-444444444401';

alter table public.gas_products alter column distributor_id set not null;
alter table public.shop_items alter column distributor_id set not null;
alter table public.delivery_zones alter column distributor_id set not null;
alter table public.riders alter column distributor_id set not null;
alter table public.orders alter column distributor_id set not null;

create index if not exists gas_products_distributor_idx
  on public.gas_products (distributor_id, sort_order);
create index if not exists shop_items_distributor_idx
  on public.shop_items (distributor_id, sort_order);
create index if not exists delivery_zones_distributor_idx
  on public.delivery_zones (distributor_id, delivery_fee_fcfa);
create index if not exists riders_distributor_idx
  on public.riders (distributor_id, approval_status);
create index if not exists orders_distributor_created_idx
  on public.orders (distributor_id, created_at desc);

-- Two depots may each sell a "Regulator / Valve Head": the catalogue is per
-- tenant now, so the name is unique per depot instead of globally.
drop index if exists public.shop_items_name_en_key;
create unique index if not exists shop_items_distributor_name_key
  on public.shop_items (distributor_id, lower(name_en));

-- ---------------------------------------------------------------------------
-- Douala and Yaoundé starter zones
-- ---------------------------------------------------------------------------

insert into public.delivery_zones
  (id, city, neighborhood, delivery_fee_fcfa, latitude, longitude, distributor_id)
values
  ('22222222-2222-4222-8222-222222222301', 'Douala', 'Akwa', 1500, 4.0500, 9.7000, '44444444-4444-4444-8444-444444444403'),
  ('22222222-2222-4222-8222-222222222302', 'Douala', 'Bonapriso', 1800, 4.0300, 9.6900, '44444444-4444-4444-8444-444444444403'),
  ('22222222-2222-4222-8222-222222222303', 'Douala', 'Bonamoussadi', 2000, 4.0900, 9.7400, '44444444-4444-4444-8444-444444444403'),
  ('22222222-2222-4222-8222-222222222304', 'Douala', 'Makepe', 1800, 4.0700, 9.7600, '44444444-4444-4444-8444-444444444403'),
  ('22222222-2222-4222-8222-222222222305', 'Douala', 'Logbessou', 2200, 4.0900, 9.7900, '44444444-4444-4444-8444-444444444403'),
  ('22222222-2222-4222-8222-222222222306', 'Douala', 'Ndokotti', 1500, 4.0400, 9.7200, '44444444-4444-4444-8444-444444444403'),
  ('22222222-2222-4222-8222-222222222307', 'Douala', 'Deido', 1600, 4.0600, 9.7100, '44444444-4444-4444-8444-444444444403'),
  ('22222222-2222-4222-8222-222222222308', 'Douala', 'Bonaberi', 2500, 4.0700, 9.6700, '44444444-4444-4444-8444-444444444403'),
  ('22222222-2222-4222-8222-222222222401', 'Yaoundé', 'Bastos', 1500, 3.8900, 11.5100, '44444444-4444-4444-8444-444444444404'),
  ('22222222-2222-4222-8222-222222222402', 'Yaoundé', 'Biyem-Assi', 1800, 3.8300, 11.4900, '44444444-4444-4444-8444-444444444404'),
  ('22222222-2222-4222-8222-222222222403', 'Yaoundé', 'Mvan', 2000, 3.8200, 11.5300, '44444444-4444-4444-8444-444444444404'),
  ('22222222-2222-4222-8222-222222222404', 'Yaoundé', 'Nlongkak', 1500, 3.8900, 11.5200, '44444444-4444-4444-8444-444444444404'),
  ('22222222-2222-4222-8222-222222222405', 'Yaoundé', 'Mendong', 1800, 3.8400, 11.5000, '44444444-4444-4444-8444-444444444404'),
  ('22222222-2222-4222-8222-222222222406', 'Yaoundé', 'Essos', 1700, 3.8800, 11.5300, '44444444-4444-4444-8444-444444444404'),
  ('22222222-2222-4222-8222-222222222407', 'Yaoundé', 'Tsinga', 1500, 3.8900, 11.5300, '44444444-4444-4444-8444-444444444404'),
  ('22222222-2222-4222-8222-222222222408', 'Yaoundé', 'Odza', 2500, 3.8000, 11.5200, '44444444-4444-4444-8444-444444444404')
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Tenant helpers
-- ---------------------------------------------------------------------------
-- All three are security definer so a policy on `distributors` can consult the
-- table without recursing into its own RLS.

create or replace function app_private.distributor_is_approved(p_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select exists (
    select 1 from public.distributors d
    where d.id = p_id and d.approval_status = 'approved'
  );
$$;

-- The approved depot the signed-in account owns, or null.
create or replace function app_private.my_distributor_id()
returns uuid
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select d.id
  from public.distributors d
  where d.owner_user_id = auth.uid()
    and d.approval_status = 'approved'
  limit 1;
$$;

-- True when the caller owns that specific depot, approved or not: the portal
-- still shows a depot whose approval was suspended, read-only.
create or replace function app_private.owns_distributor(p_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select exists (
    select 1 from public.distributors d
    where d.id = p_id and d.owner_user_id = auth.uid()
  );
$$;

revoke all on function app_private.distributor_is_approved(uuid) from public;
revoke all on function app_private.my_distributor_id() from public;
revoke all on function app_private.owns_distributor(uuid) from public;
grant execute on function app_private.distributor_is_approved(uuid) to anon, authenticated;
grant execute on function app_private.my_distributor_id() to anon, authenticated;
grant execute on function app_private.owns_distributor(uuid) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Distributor self-service guard
-- ---------------------------------------------------------------------------
-- RLS decides which distributor row an owner may touch; the verdict, the
-- commission and the created date are pinned here because row policies cannot
-- restrict columns. An admin (and service-role tooling) is exempt.

create or replace function public.distributors_guard_self_service()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or app_private.is_active_admin() then
    return new;
  end if;

  if new.owner_user_id is distinct from v_uid then
    raise exception 'a distributor application must belong to the signed-in account'
      using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new.id := coalesce(new.id, gen_random_uuid());
    new.approval_status := 'pending';
    new.commission_rate := 0.05;
    new.rating := 5.0;
    new.created_at := coalesce(new.created_at, now());
    return new;
  end if;

  new.id := old.id;
  new.owner_user_id := old.owner_user_id;
  new.approval_status := old.approval_status;
  new.commission_rate := old.commission_rate;
  new.rating := old.rating;
  new.created_at := old.created_at;

  if btrim(coalesce(new.business_name, '')) = ''
     or btrim(coalesce(new.phone, '')) = '' then
    raise exception 'a distributor needs a business name and phone'
      using errcode = '22000';
  end if;

  return new;
end;
$$;

revoke all on function public.distributors_guard_self_service()
  from public, anon, authenticated;

drop trigger if exists distributors_guard_self_service on public.distributors;
create trigger distributors_guard_self_service
  before insert or update on public.distributors
  for each row execute function public.distributors_guard_self_service();

-- ---------------------------------------------------------------------------
-- Riders belong to a depot in their own city
-- ---------------------------------------------------------------------------

create or replace function public.riders_guard_distributor()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
  v_city text;
  v_fallback uuid;
begin
  if tg_op = 'UPDATE' then
    new.distributor_id := coalesce(new.distributor_id, old.distributor_id);
  end if;

  -- Admin and service-role rows follow the rider's city automatically.
  if v_uid is null or app_private.is_active_admin() then
    select d.city into v_city
      from public.distributors d
     where d.id = new.distributor_id;

    if v_city is null or v_city <> new.city then
      select d.id into v_fallback
        from public.distributors d
       where d.city = new.city
       order by (d.approval_status = 'approved') desc, d.created_at asc
       limit 1;
      if v_fallback is not null then
        new.distributor_id := v_fallback;
      end if;
    end if;
    return new;
  end if;

  if new.distributor_id is null then
    raise exception 'choose the depot you will ride for' using errcode = '22000';
  end if;

  select d.city into v_city
    from public.distributors d
   where d.id = new.distributor_id
     and d.approval_status = 'approved';

  if v_city is null then
    raise exception 'that depot is not approved yet' using errcode = '42501';
  end if;

  if lower(v_city) <> lower(new.city) then
    raise exception 'a rider can only join a depot in their own city'
      using errcode = '22000';
  end if;

  if tg_op = 'UPDATE' then
    new.distributor_id := old.distributor_id;
  end if;

  return new;
end;
$$;

revoke all on function public.riders_guard_distributor()
  from public, anon, authenticated;

drop trigger if exists riders_guard_distributor on public.riders;
create trigger riders_guard_distributor
  before insert or update on public.riders
  for each row execute function public.riders_guard_distributor();

-- A depot owner is the admin of their own roster: they approve, reject and
-- suspend the riders who applied to their depot, and add phone-call riders.
-- The account link, the depot, the rating and the dispatch mode stay pinned.
create or replace function public.riders_guard_self_service()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
begin
  -- Admin-created rows (and service-role tooling) are already trusted.
  if v_uid is null or app_private.is_active_admin() then
    return new;
  end if;

  -- The owner of the depot vouches for its riders.
  if app_private.owns_distributor(new.distributor_id) then
    if tg_op = 'UPDATE' then
      new.id := old.id;
      new.user_id := old.user_id;
      new.distributor_id := old.distributor_id;
      new.rating := old.rating;
      if old.user_id is not null then
        new.uses_app := old.uses_app;
      end if;
      if new.approval_status <> 'approved' then
        new.is_online := false;
      end if;
    end if;
    return new;
  end if;

  if new.user_id is distinct from v_uid then
    raise exception 'a rider application must belong to the signed-in account'
      using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    -- A new application always starts pending and off shift.
    new.approval_status := 'pending';
    new.is_online := false;
    new.plate_number := coalesce(
      nullif(btrim(coalesce(new.plate_number, '')), ''),
      btrim(coalesce(new.bike_plate, ''))
    );
    new.bike_plate := coalesce(
      nullif(btrim(coalesce(new.bike_plate, '')), ''),
      new.plate_number
    );
    return new;
  end if;

  -- A rider can correct their own details, but never the verdict, the account,
  -- the dispatch mode an admin chose, or the rating.
  new.id := old.id;
  new.user_id := old.user_id;
  new.approval_status := old.approval_status;
  new.uses_app := old.uses_app;
  new.rating := old.rating;
  new.bike_plate := coalesce(
    nullif(btrim(coalesce(new.bike_plate, '')), ''),
    old.bike_plate
  );
  new.plate_number := coalesce(new.plate_number, new.bike_plate);

  if old.approval_status <> 'approved' then
    new.is_online := false;
  end if;

  return new;
end;
$$;

revoke all on function public.riders_guard_self_service()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Orders: one depot per order
-- ---------------------------------------------------------------------------

create or replace function public.orders_guard_insert()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_price integer := 0;
  v_fee integer := 0;
  v_accessory_total integer := 0;
  v_is_client boolean := coalesce(auth.role(), '') in ('anon', 'authenticated');
  v_distributor uuid := new.distributor_id;
  v_city text;
begin
  if new.product_id is not null then
    select p.refill_price_fcfa, p.distributor_id
      into v_price, v_distributor
      from public.gas_products p
     where p.id = new.product_id;

    if v_price is null then
      raise exception 'unknown gas product' using errcode = '22000';
    end if;
  end if;

  if v_distributor is null then
    v_distributor := '44444444-4444-4444-8444-444444444401';
  end if;

  select d.city into v_city
    from public.distributors d
   where d.id = v_distributor;

  if v_city is null then
    raise exception 'unknown distributor' using errcode = '22000';
  end if;

  new.distributor_id := v_distributor;
  -- The depot owns the city; a client cannot claim a different one.
  new.city := v_city;

  new.accessory_items := app_private.sanitize_accessory_items(
    new.accessory_items,
    v_distributor
  );

  select coalesce(sum((line->>'total_fcfa')::integer), 0)
    into v_accessory_total
    from jsonb_array_elements(new.accessory_items) as line;

  if new.product_id is null and v_accessory_total <= 0 then
    raise exception 'order needs a cylinder refill or an accessory'
      using errcode = '22000';
  end if;

  -- Fee from this depot's zone for the chosen neighbourhood.
  select z.delivery_fee_fcfa into v_fee
    from public.delivery_zones z
   where z.distributor_id = v_distributor
     and z.neighborhood = new.neighborhood
   order by z.delivery_fee_fcfa asc
   limit 1;

  if v_fee is null then
    raise exception 'that neighbourhood is not served by this distributor'
      using errcode = '22000';
  end if;

  if new.product_id is null then
    new.quantity := 0;
  else
    new.quantity := greatest(coalesce(new.quantity, 1), 1);
  end if;

  new.subtotal_fcfa := v_price * new.quantity + v_accessory_total;
  new.delivery_fee_fcfa := v_fee;
  new.total_fcfa := new.subtotal_fcfa + new.delivery_fee_fcfa;
  new.order_type := case when new.product_id is null then 'accessories' else 'refill' end;

  if v_is_client then
    new.payment_status := 'pending';
  end if;

  return new;
end;
$$;

revoke all on function public.orders_guard_insert() from public, anon, authenticated;

-- Accessory pricing now has to stay inside the order's depot.
create or replace function app_private.sanitize_accessory_items(
  p_items jsonb,
  p_distributor uuid
)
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
    if p_distributor is not null
       and v_item.distributor_id is distinct from p_distributor then
      raise exception 'shop item belongs to another distributor: %',
        v_item.name_en using errcode = '22000';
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

revoke all on function app_private.sanitize_accessory_items(jsonb, uuid)
  from public, anon, authenticated;
-- Keep the one-argument form working for any other caller.
create or replace function app_private.sanitize_accessory_items(p_items jsonb)
returns jsonb
language sql
security definer
set search_path = app_private, public, pg_catalog
as $$
  select app_private.sanitize_accessory_items(p_items, null::uuid);
$$;

revoke all on function app_private.sanitize_accessory_items(jsonb)
  from public, anon, authenticated;

-- A rider may only be handed an order of their own depot.
create or replace function public.orders_guard_rider_depot()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_depot uuid;
begin
  if new.rider_id is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.rider_id is not distinct from old.rider_id then
    return new;
  end if;

  select r.distributor_id into v_depot
    from public.riders r
   where r.id = new.rider_id;

  if v_depot is distinct from new.distributor_id then
    raise exception 'that rider belongs to another distributor'
      using errcode = '22000';
  end if;

  return new;
end;
$$;

revoke all on function public.orders_guard_rider_depot()
  from public, anon, authenticated;

drop trigger if exists orders_guard_rider_depot on public.orders;
create trigger orders_guard_rider_depot
  before insert or update on public.orders
  for each row execute function public.orders_guard_rider_depot();

-- Pin the tenant on every client update, next to the money fields.
create or replace function public.orders_enforce_flow()
returns trigger
language plpgsql
security definer
set search_path = app_private, public, pg_catalog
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
  new.distributor_id := old.distributor_id;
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

  if new.order_status = 'confirmed'
     and old.order_status in ('pending', 'confirming') then
    return new;
  end if;

  if v_old_rank is null or v_new_rank is null or v_new_rank <> v_old_rank + 1 then
    raise exception 'invalid order status transition: % -> %', old.order_status, new.order_status
      using errcode = '22000';
  end if;

  return new;
end;
$$;

revoke all on function public.orders_enforce_flow() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------

alter table public.distributors enable row level security;

drop policy if exists "approved distributors are public" on public.distributors;
create policy "approved distributors are public" on public.distributors
  for select to anon, authenticated
  using (approval_status = 'approved');

drop policy if exists "owners read own distributor" on public.distributors;
create policy "owners read own distributor" on public.distributors
  for select to authenticated
  using (owner_user_id = auth.uid());

drop policy if exists "owner applies once" on public.distributors;
create policy "owner applies once" on public.distributors
  for insert to authenticated
  with check (owner_user_id = auth.uid() and approval_status = 'pending');

drop policy if exists "owner updates own distributor" on public.distributors;
create policy "owner updates own distributor" on public.distributors
  for update to authenticated
  using (owner_user_id = auth.uid())
  with check (owner_user_id = auth.uid());

drop policy if exists "admins manage distributors" on public.distributors;
create policy "admins manage distributors" on public.distributors
  for all to authenticated
  using (app_private.is_active_admin())
  with check (app_private.is_active_admin());

-- Catalogue: customers only see approved depots' rows; an owner sees and edits
-- their own depot's rows; admins keep full oversight.
drop policy if exists "catalog readable by everyone" on public.gas_products;
create policy "approved depot cylinders are public" on public.gas_products
  for select to anon, authenticated
  using (app_private.distributor_is_approved(distributor_id));

drop policy if exists "distributor manages own cylinders" on public.gas_products;
create policy "distributor manages own cylinders" on public.gas_products
  for all to authenticated
  using (app_private.my_distributor_id() = distributor_id)
  with check (app_private.my_distributor_id() = distributor_id);

drop policy if exists "shop items readable by everyone" on public.shop_items;
create policy "approved depot shop items are public" on public.shop_items
  for select to anon, authenticated
  using (
    is_available and app_private.distributor_is_approved(distributor_id)
  );

drop policy if exists "distributor manages own shop items" on public.shop_items;
create policy "distributor manages own shop items" on public.shop_items
  for all to authenticated
  using (app_private.my_distributor_id() = distributor_id)
  with check (app_private.my_distributor_id() = distributor_id);

drop policy if exists "zones readable by everyone" on public.delivery_zones;
create policy "approved depot zones are public" on public.delivery_zones
  for select to anon, authenticated
  using (app_private.distributor_is_approved(distributor_id));

drop policy if exists "distributor manages own zones" on public.delivery_zones;
create policy "distributor manages own zones" on public.delivery_zones
  for all to authenticated
  using (app_private.my_distributor_id() = distributor_id)
  with check (app_private.my_distributor_id() = distributor_id);

-- The rider roster is operations data, not a public directory.
drop policy if exists "riders readable by everyone" on public.riders;

-- The ops console still needs the roster behind its PIN session.
drop policy if exists "dispatch reads riders" on public.riders;
create policy "dispatch reads riders" on public.riders
  for select to anon, authenticated
  using (app_private.is_dispatch());

drop policy if exists "distributor reads depot riders" on public.riders;
create policy "distributor reads depot riders" on public.riders
  for select to authenticated
  using (app_private.owns_distributor(distributor_id));

drop policy if exists "distributor adds depot riders" on public.riders;
create policy "distributor adds depot riders" on public.riders
  for insert to authenticated
  with check (app_private.my_distributor_id() = distributor_id);

drop policy if exists "distributor updates depot riders" on public.riders;
create policy "distributor updates depot riders" on public.riders
  for update to authenticated
  using (app_private.owns_distributor(distributor_id))
  with check (app_private.owns_distributor(distributor_id));

drop policy if exists "distributor reads own orders" on public.orders;
create policy "distributor reads own orders" on public.orders
  for select to authenticated
  using (app_private.owns_distributor(distributor_id));

drop policy if exists "distributor advances own orders" on public.orders;
create policy "distributor advances own orders" on public.orders
  for update to authenticated
  using (app_private.my_distributor_id() = distributor_id)
  with check (app_private.my_distributor_id() = distributor_id);

-- ---------------------------------------------------------------------------
-- Distributor reads
-- ---------------------------------------------------------------------------

create or replace function public.distributor_earnings()
returns table (
  today_orders integer,
  today_cash_fcfa bigint,
  week_orders integer,
  week_cash_fcfa bigint,
  today_commission_fcfa bigint,
  week_commission_fcfa bigint,
  pending_orders integer
)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  with depot as (
    select d.id, d.commission_rate
    from public.distributors d
    where d.owner_user_id = auth.uid()
    limit 1
  ),
  orders as (
    select o.*
    from public.orders o
    join depot d on d.id = o.distributor_id
  )
  select
    count(*) filter (
      where created_at >= date_trunc('day', now())
        and order_status <> 'cancelled'
    )::integer,
    coalesce(sum(total_fcfa) filter (
      where created_at >= date_trunc('day', now())
        and order_status = 'delivered'
        and payment_method in ('cash', 'cash_on_delivery')
    ), 0)::bigint,
    count(*) filter (
      where created_at >= date_trunc('week', now())
        and order_status <> 'cancelled'
    )::integer,
    coalesce(sum(total_fcfa) filter (
      where created_at >= date_trunc('week', now())
        and order_status = 'delivered'
        and payment_method in ('cash', 'cash_on_delivery')
    ), 0)::bigint,
    coalesce(round(sum(total_fcfa) filter (
      where created_at >= date_trunc('day', now())
        and order_status = 'delivered'
    ) * (select commission_rate from depot)), 0)::bigint,
    coalesce(round(sum(total_fcfa) filter (
      where created_at >= date_trunc('week', now())
        and order_status = 'delivered'
    ) * (select commission_rate from depot)), 0)::bigint,
    count(*) filter (
      where order_status not in ('delivered', 'cancelled')
    )::integer
  from orders;
$$;

revoke all on function public.distributor_earnings() from public, anon;
grant execute on function public.distributor_earnings() to authenticated;

comment on function public.distributor_earnings() is
  'Cash-on-delivery revenue and platform commission for the signed-in distributor owner, today and this week.';

create or replace function public.platform_analytics()
returns table (
  scope text,
  city text,
  distributor_id uuid,
  business_name text,
  orders_count integer,
  gmv_fcfa bigint,
  commission_fcfa bigint
)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  with rows as (
    select
      d.city,
      d.id,
      d.business_name,
      d.commission_rate,
      count(o.id) filter (where o.order_status <> 'cancelled')::integer as orders_count,
      coalesce(sum(o.total_fcfa) filter (where o.order_status <> 'cancelled'), 0)::bigint as gmv,
      coalesce(round(sum(o.total_fcfa) filter (where o.order_status = 'delivered')
        * d.commission_rate), 0)::bigint as commission
    from public.distributors d
    left join public.orders o on o.distributor_id = d.id
    where app_private.is_active_admin()
    group by d.city, d.id, d.business_name, d.commission_rate
  )
  select 'distributor'::text, city, id, business_name, orders_count, gmv, commission
    from rows
  union all
  select 'city'::text, city, null, null, sum(orders_count)::integer,
         sum(gmv)::bigint, sum(commission)::bigint
    from rows
   group by city
  union all
  select 'platform'::text, 'All Cities', null, null, sum(orders_count)::integer,
         sum(gmv)::bigint, sum(commission)::bigint
    from rows;
$$;

revoke all on function public.platform_analytics() from public, anon;
grant execute on function public.platform_analytics() to authenticated;

comment on function public.platform_analytics() is
  'Platform GMV and commission per distributor, per city and overall. Returns nothing to anyone who is not an active admin.';

-- ---------------------------------------------------------------------------
-- Storage: a depot owner may upload their own product photos
-- ---------------------------------------------------------------------------

drop policy if exists "distributors upload shop images" on storage.objects;
create policy "distributors upload shop images" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'shop-images'
    and app_private.my_distributor_id() is not null
  );

drop policy if exists "distributors overwrite shop images" on storage.objects;
create policy "distributors overwrite shop images" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'shop-images'
    and app_private.my_distributor_id() is not null
  )
  with check (
    bucket_id = 'shop-images'
    and app_private.my_distributor_id() is not null
  );

drop policy if exists "distributors delete shop images" on storage.objects;
create policy "distributors delete shop images" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'shop-images'
    and app_private.my_distributor_id() is not null
  );

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------

grant select, insert, update on public.distributors to anon, authenticated;
revoke delete on public.distributors from anon, authenticated;

-- The policies and helpers above live in app_private; without USAGE the
-- authenticated role fails every `app_private.*` call with
-- "permission denied for schema app_private".
grant usage on schema app_private to anon, authenticated;

notify pgrst, 'reload schema';
