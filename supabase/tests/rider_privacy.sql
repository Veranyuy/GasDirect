-- Run against a migrated database:
--   psql "$SUPABASE_DB_URL" -f supabase/tests/rider_privacy.sql
-- Everything rolls back.

begin;

do $$
declare
  v_order uuid := '11111111-2222-4333-8444-555555555555';
  v_delivered uuid := '11111111-2222-4333-8444-666666666666';
  v_cancelled uuid := '11111111-2222-4333-8444-777777777777';
  v_rider uuid;
  v_product uuid;
  v_city text;
  v_hood text;
begin
  select id into v_rider from public.riders order by full_name limit 1;
  select id into v_product from public.gas_products order by sort_order limit 1;
  select city, neighborhood into v_city, v_hood
    from public.delivery_zones order by city, neighborhood limit 1;

  insert into public.orders (
    id, guest_id, rider_id, product_id, quantity, city, neighborhood,
    landmark_note, delivery_lat, delivery_lng, customer_phone,
    payment_method, order_status
  ) values (
    v_order, 'privacy-old-guest', v_rider, v_product, 1, v_city, v_hood,
    'privacy test', 4.148, 9.293, '671234567',
    'cash_on_delivery', 'en_route'
  );

  -- Same owner, but history: delivered and cancelled orders must not leak a
  -- live rider card.
  insert into public.orders (
    id, guest_id, rider_id, product_id, quantity, city, neighborhood,
    landmark_note, delivery_lat, delivery_lng, customer_phone,
    payment_method, order_status
  ) values (
    v_delivered, 'privacy-old-guest', v_rider, v_product, 1, v_city, v_hood,
    'privacy delivered', 4.148, 9.293, '671234567',
    'cash_on_delivery', 'delivered'
  ), (
    v_cancelled, 'privacy-old-guest', v_rider, v_product, 1, v_city, v_hood,
    'privacy cancelled', 4.148, 9.293, '671234567',
    'cash_on_delivery', 'cancelled'
  );

  insert into app_private.dispatch_sessions (token, expires_at)
  values ('99999999-8888-4777-8666-555555555555', now() + interval '1 hour');

  perform set_config(
    'request.headers',
    '{"x-guest-id":"privacy-old-guest"}',
    true
  );
end;
$$;

set local role anon;

do $$
declare
  v_order uuid := '11111111-2222-4333-8444-555555555555';
  v_delivered uuid := '11111111-2222-4333-8444-666666666666';
  v_cancelled uuid := '11111111-2222-4333-8444-777777777777';
  v_count integer;
  v_name text;
begin
  -- The table is not readable by an anonymous guest.
  select count(*) into v_count from public.riders;
  if v_count <> 0 then
    raise exception 'anon selected % rider rows', v_count;
  end if;

  -- The owner gets exactly the assigned rider's safe card for a live order.
  select count(*) into v_count from public.guest_order_rider(v_order);
  if v_count <> 1 then
    raise exception 'owner rider RPC returned % rows', v_count;
  end if;

  select rider_name into v_name from public.guest_order_rider(v_order);
  if v_name is null or btrim(v_name) = '' then
    raise exception 'active order rider card lost its name';
  end if;

  -- Delivered and cancelled orders are history: no rider card, same owner.
  select count(*) into v_count from public.guest_order_rider(v_delivered);
  if v_count <> 0 then
    raise exception 'delivered order returned % rider rows', v_count;
  end if;

  select count(*) into v_count from public.guest_order_rider(v_cancelled);
  if v_count <> 0 then
    raise exception 'cancelled order returned % rider rows', v_count;
  end if;

  -- Another guest gets nothing.
  perform set_config(
    'request.headers',
    '{"x-guest-id":"someone-else"}',
    true
  );
  select count(*) into v_count from public.guest_order_rider(v_order);
  if v_count <> 0 then
    raise exception 'foreign guest saw % rider rows', v_count;
  end if;

  -- A dispatch session still sees the full table.
  perform set_config(
    'request.headers',
    '{"x-dispatch-token":"99999999-8888-4777-8666-555555555555"}',
    true
  );
  select count(*) into v_count from public.riders;
  if v_count < 1 then
    raise exception 'dispatch session could not read riders';
  end if;

  -- ...and the rider card for history too, so dispatch keeps full access.
  select count(*) into v_count from public.guest_order_rider(v_delivered);
  if v_count <> 1 then
    raise exception 'dispatch lost the delivered order rider card';
  end if;
end;
$$;

reset role;

-- Live GPS is published only while the rider is on a delivery, the same status
-- window as the rider card above.
do $$
declare
  v_order uuid := '11111111-2222-4333-8444-555555555555';
  v_idle uuid := '11111111-2222-4333-8444-999999999999';
  v_rider uuid;
begin
  select rider_id into v_rider from public.orders where id = v_order;
  if not app_private.rider_has_active_order(v_rider) then
    raise exception 'active delivery rider is not trackable';
  end if;

  insert into public.riders (id, full_name, phone, bike_plate, city)
  values (v_idle, 'Idle Rider', '600000000', 'SW 000 AA', 'Buea');

  if app_private.rider_has_active_order(v_idle) then
    raise exception 'idle rider was treated as trackable';
  end if;

  -- A rider with no GPS fix can still be assigned; the location payload then
  -- carries null coordinates, which the tracking screen already ignores.
  update public.orders set rider_id = v_idle where id = v_order;
  update public.riders set is_online = true where id = v_idle;

  if not app_private.rider_has_active_order(v_idle) then
    raise exception 'assigned rider was not recognised as trackable';
  end if;
end;
$$;

rollback;
