-- ---------------------------------------------------------------------------
-- Depot answer: an incoming order is accepted or declined by its depot
-- ---------------------------------------------------------------------------
-- A new order waits in `confirming` for the depot that owns it, but the portal
-- only had "advance", which moved the row without ever answering it, and the
-- customer already read "Confirmed" from the moment checkout returned.
--
-- `accept_depot_order` moves the order to `confirmed`, the state dispatch may
-- pick up. `decline_depot_order` closes it as `cancelled` with a reason code
-- and an optional note, so the customer reads why instead of a bare
-- cancellation and can order again from another depot. Both run SECURITY
-- DEFINER, lock the row first, and prove the caller owns that depot (or is an
-- active admin), so no client can answer another depot's order. Every other
-- write still goes through the flow guard, which now pins the answer fields.

alter table public.orders
  add column if not exists decline_code text,
  add column if not exists decline_note text,
  add column if not exists declined_at timestamptz,
  add column if not exists declined_by uuid;

-- Either the order carries no answer at all, or it is a cancelled order with a
-- known reason and the moment it was given.
alter table public.orders drop constraint if exists orders_decline_shape;
alter table public.orders
  add constraint orders_decline_shape check (
    case
      when decline_code is null then
        decline_note is null
        and declined_at is null
        and declined_by is null
      else
        order_status = 'cancelled'
        and decline_code in ('out_of_stock', 'closing_soon', 'no_rider', 'other')
        and declined_at is not null
        and (decline_note is null or length(decline_note) between 4 and 280)
    end
  );

-- Pin the answer: only the two RPCs (definer-owned, so the guard returns early)
-- may write it. A client cannot fake an acceptance, rewrite a reason or clear a
-- decline.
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
  new.decline_code := old.decline_code;
  new.decline_note := old.decline_note;
  new.declined_at := old.declined_at;
  new.declined_by := old.declined_by;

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

-- A client's insert starts unanswered: no forged acceptance, no pre-made
-- decline. The platform's own tooling (service role, dispatch) is exempt.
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
    -- Only the depot's answer decides `confirmed`; checkout is always pending.
    new.order_status := 'confirming';
    new.decline_code := null;
    new.decline_note := null;
    new.declined_at := null;
    new.declined_by := null;
  end if;

  return new;
end;
$$;

revoke all on function public.orders_guard_insert() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Accept / decline
-- ---------------------------------------------------------------------------

create or replace function public.accept_depot_order(p_order_id uuid)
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
    app_private.is_active_admin()
    or (
      app_private.owns_distributor(v_order.distributor_id)
      and app_private.distributor_is_approved(v_order.distributor_id)
    )
  ) then
    raise exception 'not your depot order' using errcode = '42501';
  end if;

  -- `pending` covers rows written before checkout stamped `confirming`.
  if v_order.order_status is null
     or v_order.order_status not in ('pending', 'confirming') then
    raise exception 'order already answered' using errcode = '22000';
  end if;

  update public.orders
     set order_status = 'confirmed'
   where id = p_order_id;

  return true;
end;
$$;

revoke all on function public.accept_depot_order(uuid) from public;
grant execute on function public.accept_depot_order(uuid) to authenticated;

create or replace function public.decline_depot_order(
  p_order_id uuid,
  p_code text,
  p_note text default null
)
returns boolean
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_order public.orders;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  select * into v_order
    from public.orders
   where id = p_order_id
   for update;

  if not found then
    raise exception 'order not found' using errcode = '22000';
  end if;

  if not (
    app_private.is_active_admin()
    or (
      app_private.owns_distributor(v_order.distributor_id)
      and app_private.distributor_is_approved(v_order.distributor_id)
    )
  ) then
    raise exception 'not your depot order' using errcode = '42501';
  end if;

  if p_code is null
     or p_code not in ('out_of_stock', 'closing_soon', 'no_rider', 'other') then
    raise exception 'unknown decline reason' using errcode = '22000';
  end if;

  -- "Other" is only useful with words; a preset may carry a short note too.
  if p_code = 'other' and (v_note is null or length(v_note) < 4) then
    raise exception 'a note is required for another reason' using errcode = '22000';
  end if;

  if v_note is not null then
    v_note := left(v_note, 280);
  end if;

  if v_order.order_status is null
     or v_order.order_status not in ('pending', 'confirming') then
    raise exception 'order already answered' using errcode = '22000';
  end if;

  -- The cancelled transition makes `orders_restock_cancelled` put reserved
  -- extras back on the shelf.
  update public.orders
     set order_status = 'cancelled',
         decline_code = p_code,
         decline_note = v_note,
         declined_at = now(),
         declined_by = auth.uid()
   where id = p_order_id;

  return true;
end;
$$;

revoke all on function public.decline_depot_order(uuid, text, text) from public;
grant execute on function public.decline_depot_order(uuid, text, text) to authenticated;

-- A customer may still call the order off after the depot accepted it: nothing
-- has been dispatched before `picked_up`. Without this, accepting an order
-- would silently close the cancel window the app still offers.
create or replace function public.cancel_order(p_order_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_order public.orders;
  v_uid uuid := auth.uid();
begin
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'order not found' using errcode = '22000';
  end if;

  -- Recovered orders still belong to the guest that placed them; the phone
  -- lookup only grants a read.
  if not (
    (
      v_order.guest_id is not null
      and v_order.guest_id = app_private.request_header('x-guest-id')
    )
    or (v_order.customer_id is not null and v_order.customer_id = v_uid)
  ) then
    raise exception 'not your order' using errcode = '42501';
  end if;

  -- `confirming` is where every new order starts, `confirmed` is the depot's
  -- acceptance; both are still before a rider has the cylinder.
  if v_order.order_status is null
     or v_order.order_status not in ('pending', 'confirming', 'confirmed') then
    raise exception 'order already dispatched' using errcode = '22000';
  end if;

  update public.orders
     set order_status = 'cancelled'
   where id = p_order_id;

  return true;
end;
$$;

revoke all on function public.cancel_order(uuid) from public;
grant execute on function public.cancel_order(uuid) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Broadcasts carry the answer
-- ---------------------------------------------------------------------------
-- The customer's tracking screen must show the reason the moment it lands, not
-- after a manual refresh, so `order_changed` gains the three answer fields.

create or replace function public.orders_broadcast()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_rider jsonb;
  v_is_new boolean := tg_op = 'INSERT';
  v_assigned boolean := false;
begin
  -- OLD is not assigned on INSERT, so only read it on UPDATE.
  if tg_op = 'UPDATE' then
    v_assigned := new.rider_id is distinct from old.rider_id;
  elsif tg_op = 'INSERT' then
    v_assigned := new.rider_id is not null;
  end if;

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
      'decline_code', new.decline_code,
      'decline_note', new.decline_note,
      'declined_at', new.declined_at,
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

  perform realtime.send(
    jsonb_build_object(
      'order_id', new.id,
      'status', new.order_status,
      'is_new', v_is_new,
      'rider_assigned', v_assigned,
      'neighborhood', new.neighborhood,
      'city', new.city,
      'total_fcfa', new.total_fcfa
    ),
    'depot_order',
    'depot:' || new.distributor_id::text,
    false
  );

  if new.rider_id is not null then
    perform realtime.send(
      jsonb_build_object(
        'order_id', new.id,
        'status', new.order_status,
        'rider_assigned', v_assigned,
        'neighborhood', new.neighborhood,
        'city', new.city,
        'total_fcfa', new.total_fcfa
      ),
      'rider_order',
      'rider-orders:' || new.rider_id::text,
      false
    );
  end if;

  return new;
end;
$$;

revoke all on function public.orders_broadcast() from public, anon, authenticated;

notify pgrst, 'reload schema';
