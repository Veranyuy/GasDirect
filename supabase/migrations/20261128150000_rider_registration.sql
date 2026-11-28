-- Rider registration, verification and dual-mode dispatch.
--
-- Anyone who wants to ride for GazDirect first registers a normal account, then
-- applies here. `riders.user_id` links the application to that account; the row
-- starts as `pending` and only an active admin can approve, reject or suspend
-- it. The application is deliberately self-service for the rider and admin-only
-- for the verdict, so the same table carries:
--
--   approval_status  pending | approved | rejected | suspended
--   uses_app         true  = smartphone rider who updates deliveries in the app
--                    false = phone-call-only rider, dispatched by voice
--   vehicle_type     motorbike | tricycle
--   plate_number     the plate shown to the customer on a phone delivery
--   id_number        national ID / licence, for admin verification only
--
-- Legacy phone-only riders (no account) stay valid: `user_id` is nullable and
-- every row that existed before this migration is approved.

-- ---------------------------------------------------------------------------
-- Columns
-- ---------------------------------------------------------------------------

alter table public.riders
  add column if not exists user_id uuid references auth.users(id) on delete set null,
  add column if not exists vehicle_type text not null default 'motorbike',
  add column if not exists plate_number text,
  add column if not exists id_number text,
  add column if not exists approval_status text not null default 'pending';

alter table public.riders alter column city set default 'Buea';

-- Rows that were already on the roster (seeded or added by an admin before
-- self-registration existed) are trusted and keep working.
update public.riders
   set approval_status = 'approved'
 where approval_status = 'pending'
   and user_id is null;

update public.riders
   set plate_number = bike_plate
 where plate_number is null;

comment on column public.riders.user_id is
  'The auth account that applied to ride; null for a phone-only rider created by an admin.';
comment on column public.riders.approval_status is
  'Only an active admin moves a rider out of pending. Approved app riders can read and advance their own deliveries.';
comment on column public.riders.vehicle_type is
  'motorbike or tricycle, shown to dispatch when choosing a rider.';
comment on column public.riders.id_number is
  'National ID or riding licence, verified by an admin. Never exposed to customers.';

alter table public.riders drop constraint if exists riders_vehicle_type_check;
alter table public.riders
  add constraint riders_vehicle_type_check
  check (vehicle_type in ('motorbike', 'tricycle'));

alter table public.riders drop constraint if exists riders_approval_status_check;
alter table public.riders
  add constraint riders_approval_status_check
  check (approval_status in ('pending', 'approved', 'rejected', 'suspended'));

-- One application per account.
create unique index if not exists riders_user_id_key
  on public.riders (user_id)
  where user_id is not null;

create index if not exists riders_approval_status_idx
  on public.riders (approval_status);

-- ---------------------------------------------------------------------------
-- Self-service guard
-- ---------------------------------------------------------------------------
-- Row-level security can decide *which* row a rider touches, not which columns,
-- so the columns that carry the verdict are pinned here. An admin is exempt:
-- approving, rejecting, suspending and switching dispatch mode are admin acts.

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

drop trigger if exists riders_guard_self_service on public.riders;
create trigger riders_guard_self_service
  before insert or update on public.riders
  for each row execute function public.riders_guard_self_service();

-- ---------------------------------------------------------------------------
-- Orders: a rider may only move their own delivery, never re-assign it
-- ---------------------------------------------------------------------------
-- `orders_enforce_flow` already pins the money, address and customer fields and
-- allows one status step at a time. Assignment and the tracking switch need
-- their own guard because the admin panel and the ops PIN session are the only
-- writers allowed to change them.

create or replace function public.orders_guard_rider_writes()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
begin
  if app_private.is_active_admin() or app_private.is_dispatch() then
    return new;
  end if;

  new.rider_id := old.rider_id;
  new.is_tracked := old.is_tracked;
  return new;
end;
$$;

revoke all on function public.orders_guard_rider_writes()
  from public, anon, authenticated;

drop trigger if exists orders_guard_rider_writes on public.orders;
create trigger orders_guard_rider_writes
  before update on public.orders
  for each row execute function public.orders_guard_rider_writes();

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------

drop policy if exists "rider reads own profile" on public.riders;
create policy "rider reads own profile" on public.riders
  for select to authenticated
  using (user_id = auth.uid());

drop policy if exists "rider applies once" on public.riders;
create policy "rider applies once" on public.riders
  for insert to authenticated
  with check (user_id = auth.uid() and approval_status = 'pending');

drop policy if exists "rider updates own profile" on public.riders;
create policy "rider updates own profile" on public.riders
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "rider reads own deliveries" on public.orders;
create policy "rider reads own deliveries" on public.orders
  for select to authenticated
  using (
    exists (
      select 1
      from public.riders r
      where r.id = orders.rider_id
        and r.user_id = auth.uid()
        and r.approval_status = 'approved'
    )
  );

drop policy if exists "rider advances own delivery" on public.orders;
create policy "rider advances own delivery" on public.orders
  for update to authenticated
  using (
    exists (
      select 1
      from public.riders r
      where r.id = orders.rider_id
        and r.user_id = auth.uid()
        and r.approval_status = 'approved'
        and r.uses_app
    )
  )
  with check (
    exists (
      select 1
      from public.riders r
      where r.id = orders.rider_id
        and r.user_id = auth.uid()
        and r.approval_status = 'approved'
        and r.uses_app
    )
  );

-- Admins still need the whole roster: the existing "admins read riders",
-- "admins add riders" and "admins edit riders" policies cover that.

-- ---------------------------------------------------------------------------
-- Rider workspace reads
-- ---------------------------------------------------------------------------
-- The job card needs the customer's name, which lives in auth.users and is not
-- reachable through the orders table. Both functions are security definer and
-- resolve the rider from auth.uid(), so a caller can never ask for another
-- rider's queue.

create or replace function public.rider_jobs()
returns table (
  id uuid,
  order_status text,
  city text,
  neighborhood text,
  landmark_note text,
  customer_name text,
  customer_phone text,
  delivery_lat double precision,
  delivery_lng double precision,
  subtotal_fcfa integer,
  delivery_fee_fcfa integer,
  total_fcfa integer,
  payment_method text,
  payment_status text,
  is_tracked boolean,
  quantity integer,
  accessory_items jsonb,
  product_id uuid,
  brand text,
  weight_kg numeric,
  unit_price_fcfa integer,
  rider_id uuid,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select
    o.id,
    o.order_status,
    o.city,
    o.neighborhood,
    o.landmark_note,
    nullif(btrim(coalesce(u.raw_user_meta_data ->> 'full_name', '')), ''),
    o.customer_phone,
    o.delivery_lat,
    o.delivery_lng,
    o.subtotal_fcfa,
    o.delivery_fee_fcfa,
    o.total_fcfa,
    o.payment_method,
    o.payment_status,
    o.is_tracked,
    o.quantity,
    o.accessory_items,
    o.product_id,
    p.brand,
    p.weight_kg,
    p.refill_price_fcfa,
    o.rider_id,
    o.created_at
  from public.orders o
  join public.riders r on r.id = o.rider_id
  left join public.gas_products p on p.id = o.product_id
  left join auth.users u on u.id = o.customer_id
  where r.user_id = auth.uid()
    and r.approval_status = 'approved'
    and r.uses_app
    and o.order_status not in ('delivered', 'cancelled')
  order by o.created_at asc;
$$;

revoke all on function public.rider_jobs() from public;
grant execute on function public.rider_jobs() to authenticated;

comment on function public.rider_jobs() is
  'Active deliveries assigned to the signed-in approved app rider, with the customer name for the drop-off card.';

create or replace function public.rider_day_summary()
returns table (delivered_count integer, cash_collected_fcfa integer)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select
    count(*)::integer,
    coalesce(
      sum(
        case
          when o.payment_method in ('cash', 'cash_on_delivery') then o.total_fcfa
          else 0
        end
      ),
      0
    )::integer
  from public.orders o
  join public.riders r on r.id = o.rider_id
  where r.user_id = auth.uid()
    and r.approval_status = 'approved'
    and o.order_status = 'delivered'
    and o.created_at >= date_trunc('day', now());
$$;

revoke all on function public.rider_day_summary() from public;
grant execute on function public.rider_day_summary() to authenticated;

comment on function public.rider_day_summary() is
  'Deliveries closed today by the signed-in rider, and the cash collected on them.';

notify pgrst, 'reload schema';
