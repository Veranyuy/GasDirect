-- Rider mode: smartphone riders and phone-call-only riders.
--
-- Riders without a smartphone are dispatched by phone: the admin calls them
-- with the drop-off details and the customer sees no live GPS, only the
-- rider's name, plate and phone number. `riders.uses_app` records which kind a
-- rider is, and `orders.is_tracked` mirrors it onto each delivery so the
-- customer app can replace the map with the "Order sent · Rider on the way"
-- card and still close the delivery.

-- ---------------------------------------------------------------------------
-- Columns
-- ---------------------------------------------------------------------------

alter table public.riders
  add column if not exists uses_app boolean not null default true;

comment on column public.riders.uses_app is
  'True for a smartphone rider who updates deliveries in the app; false for a rider dispatched by phone (no live GPS).';

-- `city` already exists; the check keeps the roster inside Buea and Limbe.
alter table public.riders drop constraint if exists riders_city_check;
alter table public.riders
  add constraint riders_city_check check (city in ('Buea', 'Limbe'));

alter table public.orders
  add column if not exists is_tracked boolean not null default true;

comment on column public.orders.is_tracked is
  'False while a delivery is handled by a phone-call-only rider: the customer sees no live GPS.';

-- ---------------------------------------------------------------------------
-- Mirror the rider's mode onto the order when it is assigned
-- ---------------------------------------------------------------------------

create or replace function public.orders_mirror_rider_tracking()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_uses_app boolean;
begin
  if new.rider_id is null then
    return new;
  end if;

  -- Only a new assignment re-derives the flag; later status updates keep the
  -- choice already stored on the order.
  if tg_op = 'UPDATE' and new.rider_id is not distinct from old.rider_id then
    return new;
  end if;

  -- An explicit is_tracked in the same statement wins, so an admin can also
  -- dispatch a smartphone rider without GPS tracking.
  if tg_op = 'UPDATE' and new.is_tracked is distinct from old.is_tracked then
    return new;
  end if;

  select r.uses_app into v_uses_app
  from public.riders r
  where r.id = new.rider_id;

  new.is_tracked := coalesce(v_uses_app, true);
  return new;
end;
$$;

revoke all on function public.orders_mirror_rider_tracking()
  from public, anon, authenticated;

drop trigger if exists orders_mirror_rider_tracking on public.orders;
create trigger orders_mirror_rider_tracking
  before insert or update on public.orders
  for each row execute function public.orders_mirror_rider_tracking();

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------
-- A rider session is the dispatch session unlocked with the ops PIN: the same
-- `x-dispatch-token` header the console sends. These policies let it move
-- statuses forward without exposing customers publicly - the customer still
-- reads only its own order, and closes a delivery through
-- `guest_confirm_delivery()` rather than a table update.

drop policy if exists "dispatch can advance orders" on public.orders;
create policy "dispatch can advance orders" on public.orders
  for update to anon, authenticated
  using (app_private.is_dispatch())
  with check (app_private.is_dispatch());

drop policy if exists "admins manage orders" on public.orders;
create policy "admins manage orders" on public.orders
  for update to authenticated
  using (app_private.is_active_admin())
  with check (app_private.is_active_admin());

-- ---------------------------------------------------------------------------
-- Rider card: the phone number is released only for a phone-call delivery
-- ---------------------------------------------------------------------------

drop function if exists public.guest_order_rider(uuid);

create function public.guest_order_rider(p_order_id uuid)
returns table (
  rider_name text,
  bike_plate text,
  rating numeric,
  latitude double precision,
  longitude double precision,
  is_online boolean,
  phone text
)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select
    r.full_name,
    r.bike_plate,
    r.rating,
    r.current_lat,
    r.current_lng,
    r.is_online,
    -- A phone-call-only delivery only works if the customer can call back.
    -- Tracked deliveries keep the number private as before.
    case when o.is_tracked then null else r.phone end
  from public.orders o
  join public.riders r on r.id = o.rider_id
  where o.id = p_order_id
    and (
      app_private.is_dispatch()
      or (
        o.guest_id is not null
        and o.guest_id = app_private.request_header('x-guest-id')
        and o.order_status not in ('delivered', 'cancelled')
      )
    )
  limit 1;
$$;

revoke all on function public.guest_order_rider(uuid) from public;
grant execute on function public.guest_order_rider(uuid) to anon, authenticated;

comment on function public.guest_order_rider(uuid) is
  'Safe rider card for the owner of an active order (x-guest-id) or a dispatch session; the phone number is returned only for a phone-call delivery.';

-- ---------------------------------------------------------------------------
-- Customer closes a phone-call delivery
-- ---------------------------------------------------------------------------

create or replace function public.guest_confirm_delivery(p_order_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_order public.orders;
begin
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'order not found' using errcode = '22000';
  end if;

  if not (
    app_private.is_dispatch()
    or (
      v_order.guest_id is not null
      and v_order.guest_id = app_private.request_header('x-guest-id')
    )
  ) then
    raise exception 'not allowed to close this order' using errcode = '42501';
  end if;

  if v_order.order_status = 'delivered' then
    return true;
  end if;

  if v_order.order_status not in
     ('en_route', 'on_the_way', 'in_transit', 'arrived') then
    raise exception 'order is not on the way yet' using errcode = '22000';
  end if;

  -- `orders_enforce_flow` accepts one step at a time, including from a
  -- security-definer function, so the arrival is written explicitly.
  update public.orders
     set order_status = 'arrived'
   where id = p_order_id
     and order_status in ('en_route', 'on_the_way', 'in_transit');

  update public.orders
     set order_status = 'delivered'
   where id = p_order_id
     and order_status = 'arrived';

  return true;
end;
$$;

revoke all on function public.guest_confirm_delivery(uuid) from public;
grant execute on function public.guest_confirm_delivery(uuid) to anon, authenticated;

comment on function public.guest_confirm_delivery(uuid) is
  'Lets the order owner (x-guest-id) or a dispatch session mark an on-the-way order delivered, so phone-call deliveries close without the admin.';

-- ---------------------------------------------------------------------------
-- Broadcast the tracking switch with the status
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
     and new.payment_status is not distinct from old.payment_status
     and new.is_tracked is not distinct from old.is_tracked then
    return new;
  end if;

  if new.rider_id is not null then
    select jsonb_build_object(
      'id', r.id,
      'name', r.full_name,
      'bike_plate', r.bike_plate,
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
      'is_tracked', new.is_tracked,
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

revoke all on function public.orders_broadcast() from public;
