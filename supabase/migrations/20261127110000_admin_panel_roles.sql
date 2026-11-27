-- Admin panel: role-based access, RLS and catalogue guards.
--
-- Two roles live in public.admin_users: `super_admin` (the single owner account,
-- which also manages the team) and `admin` (delegated staff). Membership is
-- matched on the verified `email` claim of the caller's Supabase Auth JWT, so a
-- signed-in teammate needs no per-row grants anywhere else: every policy below
-- re-checks membership at query time, which means revoking a row takes effect
-- on the next request rather than when a token expires.
--
-- Nothing here widens access for anonymous customers. The existing guest and
-- dispatch policies are untouched, except that dispatch may now promote a new
-- order from `confirming` to `confirmed` (see orders_enforce_flow).

-- ---------------------------------------------------------------------------
-- Team table
-- ---------------------------------------------------------------------------

create table if not exists public.admin_users (
  id uuid primary key default gen_random_uuid(),
  email text unique not null,
  role text not null check (role in ('super_admin', 'admin')),
  is_active boolean not null default true,
  added_by text,
  created_at timestamptz not null default now()
);

-- Emails are compared case-insensitively by every helper below, so the storage
-- form is normalised and protected by its own unique index.
create unique index if not exists admin_users_email_lower_key
  on public.admin_users (lower(email));

alter table public.admin_users enable row level security;

-- Accepts either case on input and records who granted the row. Runs before
-- the protection trigger so the owner comparison always sees lower case.
create or replace function public.admin_users_normalize()
returns trigger
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
declare
  v_email text := lower(btrim(coalesce(new.email, '')));
begin
  if v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'a valid email address is required' using errcode = '22000';
  end if;

  new.email := v_email;

  if tg_op = 'INSERT' then
    new.added_by := coalesce(
      nullif(lower(btrim(coalesce(auth.jwt() ->> 'email', ''))), ''),
      new.added_by
    );
    new.created_at := coalesce(new.created_at, now());
  end if;

  return new;
end;
$$;

-- The owner row is immutable in the ways that matter: it can never be deleted,
-- deactivated, renamed or demoted, not even from the SQL editor.
create or replace function public.admin_users_protect_owner()
returns trigger
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
declare
  v_owner constant text := 'veranyuykarlayuni@gmail.com';
begin
  if tg_op = 'DELETE' then
    if lower(old.email) = v_owner then
      raise exception 'the super admin account cannot be removed'
        using errcode = '22000';
    end if;
    return old;
  end if;

  if lower(old.email) = v_owner then
    if lower(coalesce(new.email, '')) <> v_owner then
      raise exception 'the super admin email cannot be changed'
        using errcode = '22000';
    end if;
    if new.role <> 'super_admin' then
      raise exception 'the super admin cannot be demoted'
        using errcode = '22000';
    end if;
    if not new.is_active then
      raise exception 'the super admin cannot be deactivated'
        using errcode = '22000';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists admin_users_normalize on public.admin_users;
create trigger admin_users_normalize
  before insert or update on public.admin_users
  for each row execute function public.admin_users_normalize();

drop trigger if exists admin_users_protect_owner on public.admin_users;
create trigger admin_users_protect_owner
  before update or delete on public.admin_users
  for each row execute function public.admin_users_protect_owner();

-- ---------------------------------------------------------------------------
-- Membership helpers
-- ---------------------------------------------------------------------------

create or replace function app_private.is_active_admin()
returns boolean
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select exists (
    select 1
    from public.admin_users u
    where u.is_active
      and lower(u.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;

create or replace function app_private.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select exists (
    select 1
    from public.admin_users u
    where u.is_active
      and u.role = 'super_admin'
      and lower(u.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;

revoke all on function app_private.is_active_admin() from public;
revoke all on function app_private.is_super_admin() from public;
grant execute on function app_private.is_active_admin() to anon, authenticated;
grant execute on function app_private.is_super_admin() to anon, authenticated;

-- The app's only membership read: an empty result means "not an admin", and
-- callers can never enumerate the rest of the team from it.
create or replace function public.admin_session()
returns table (
  email text,
  role text,
  is_admin boolean,
  is_super_admin boolean
)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select
    lower(u.email),
    u.role,
    true,
    u.role = 'super_admin'
  from public.admin_users u
  where u.is_active
    and lower(u.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  limit 1;
$$;

revoke all on function public.admin_session() from public;
grant execute on function public.admin_session() to anon, authenticated;

comment on function public.admin_session() is
  'Role of the signed-in admin, or no row for anyone else. Used by the app to decide whether to show the Admin Panel.';

-- ---------------------------------------------------------------------------
-- admin_users policies: only the super admin may read or change the team
-- ---------------------------------------------------------------------------

drop policy if exists "super admin reads team" on public.admin_users;
create policy "super admin reads team" on public.admin_users
  for select to authenticated
  using (app_private.is_super_admin());

drop policy if exists "super admin adds team" on public.admin_users;
create policy "super admin adds team" on public.admin_users
  for insert to authenticated
  with check (app_private.is_super_admin());

drop policy if exists "super admin updates team" on public.admin_users;
create policy "super admin updates team" on public.admin_users
  for update to authenticated
  using (app_private.is_super_admin())
  with check (app_private.is_super_admin());

drop policy if exists "super admin removes team" on public.admin_users;
create policy "super admin removes team" on public.admin_users
  for delete to authenticated
  using (app_private.is_super_admin());

-- ---------------------------------------------------------------------------
-- Orders: admins see the whole queue and may confirm / assign / advance /
-- cancel. The existing guard triggers still pin the money and customer fields,
-- so an admin cannot rewrite an order's prices or address.
-- ---------------------------------------------------------------------------

drop policy if exists "admins read orders" on public.orders;
create policy "admins read orders" on public.orders
  for select to authenticated
  using (app_private.is_active_admin());

drop policy if exists "admins manage orders" on public.orders;
create policy "admins manage orders" on public.orders
  for update to authenticated
  using (app_private.is_active_admin())
  with check (app_private.is_active_admin());

-- New orders land as `confirming`. Confirming them used to be impossible even
-- for dispatch because both spellings share a journey rank; the promotion is
-- now explicit, while every other move still has to advance exactly one step.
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

  -- confirming -> confirmed, the admin "Confirm Order" action.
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
-- Riders: admins need the full roster and may edit, add and move riders.
-- ---------------------------------------------------------------------------

drop policy if exists "admins read riders" on public.riders;
create policy "admins read riders" on public.riders
  for select to authenticated
  using (app_private.is_active_admin());

drop policy if exists "admins add riders" on public.riders;
create policy "admins add riders" on public.riders
  for insert to authenticated
  with check (app_private.is_active_admin());

drop policy if exists "admins edit riders" on public.riders;
create policy "admins edit riders" on public.riders
  for update to authenticated
  using (app_private.is_active_admin())
  with check (app_private.is_active_admin());

-- ---------------------------------------------------------------------------
-- Catalogue: admins may change only the trading fields. A guard trigger pins
-- everything else, so a stray update cannot rename a product, re-label an
-- accessory or move a zone.
-- ---------------------------------------------------------------------------

drop policy if exists "admins update cylinders" on public.gas_products;
create policy "admins update cylinders" on public.gas_products
  for update to authenticated
  using (app_private.is_active_admin())
  with check (app_private.is_active_admin());

drop policy if exists "admins read all shop items" on public.shop_items;
create policy "admins read all shop items" on public.shop_items
  for select to authenticated
  using (app_private.is_active_admin());

drop policy if exists "admins update shop items" on public.shop_items;
create policy "admins update shop items" on public.shop_items
  for update to authenticated
  using (app_private.is_active_admin())
  with check (app_private.is_active_admin());

drop policy if exists "admins update zones" on public.delivery_zones;
create policy "admins update zones" on public.delivery_zones
  for update to authenticated
  using (app_private.is_active_admin())
  with check (app_private.is_active_admin());

create or replace function public.admin_guard_trading_fields()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
begin
  -- Only admin traffic is constrained here; service-role tooling (migrations,
  -- the catalogue editor in the dashboard) is not.
  if not app_private.is_active_admin() then
    return new;
  end if;

  if tg_table_name = 'gas_products' then
    new.id := old.id;
    new.brand := old.brand;
    new.weight_kg := old.weight_kg;
    new.new_cylinder_price_fcfa := old.new_cylinder_price_fcfa;
    new.accent_hex := old.accent_hex;
    new.sort_order := old.sort_order;

    if new.refill_price_fcfa is null or new.refill_price_fcfa <= 0 then
      raise exception 'the refill price must be positive' using errcode = '22000';
    end if;
  elsif tg_table_name = 'shop_items' then
    new.id := old.id;
    new.name_en := old.name_en;
    new.name_fr := old.name_fr;
    new.category := old.category;
    new.sort_order := old.sort_order;
    new.created_at := old.created_at;

    if new.stock_qty is null or new.stock_qty < 0 then
      raise exception 'stock cannot be negative' using errcode = '22000';
    end if;
  elsif tg_table_name = 'delivery_zones' then
    new.id := old.id;
    new.city := old.city;
    new.neighborhood := old.neighborhood;
    new.latitude := old.latitude;
    new.longitude := old.longitude;

    if new.delivery_fee_fcfa is null or new.delivery_fee_fcfa < 0 then
      raise exception 'the delivery fee cannot be negative' using errcode = '22000';
    end if;
  elsif tg_table_name = 'riders' then
    new.id := old.id;
    new.city := old.city;
    new.rating := old.rating;

    if btrim(coalesce(new.full_name, '')) = ''
       or btrim(coalesce(new.phone, '')) = ''
       or btrim(coalesce(new.bike_plate, '')) = '' then
      raise exception 'riders need a name, phone and plate number'
        using errcode = '22000';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists admin_guard_gas_products on public.gas_products;
create trigger admin_guard_gas_products
  before update on public.gas_products
  for each row execute function public.admin_guard_trading_fields();

drop trigger if exists admin_guard_shop_items on public.shop_items;
create trigger admin_guard_shop_items
  before update on public.shop_items
  for each row execute function public.admin_guard_trading_fields();

drop trigger if exists admin_guard_delivery_zones on public.delivery_zones;
create trigger admin_guard_delivery_zones
  before update on public.delivery_zones
  for each row execute function public.admin_guard_trading_fields();

drop trigger if exists admin_guard_riders on public.riders;
create trigger admin_guard_riders
  before update on public.riders
  for each row execute function public.admin_guard_trading_fields();

revoke all on function public.admin_guard_trading_fields()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Grants and seed
-- ---------------------------------------------------------------------------

grant select, insert, update, delete on public.admin_users to authenticated;
revoke all on public.admin_users from anon;

insert into public.admin_users (email, role, is_active, added_by)
values (lower('veranyuykarlayuni@gmail.com'), 'super_admin', true, 'bootstrap')
on conflict (email) do update
  set role = 'super_admin',
      is_active = true;

notify pgrst, 'reload schema';
