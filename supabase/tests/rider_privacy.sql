-- Run against a migrated database:
--   psql "$SUPABASE_DB_URL" -f supabase/tests/rider_privacy.sql
-- Everything rolls back.

begin;

do $$
declare
  v_order uuid := '11111111-2222-4333-8444-555555555555';
  v_rider uuid;
  v_product uuid;
  v_city text;
  v_hood text;
  v_count integer;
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
  v_count integer;
begin
  -- The table is not readable by an anonymous guest.
  select count(*) into v_count from public.riders;
  if v_count <> 0 then
    raise exception 'anon selected % rider rows', v_count;
  end if;

  -- The owner gets exactly the assigned rider's safe card.
  select count(*) into v_count from public.guest_order_rider(v_order);
  if v_count <> 1 then
    raise exception 'owner rider RPC returned % rows', v_count;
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
end;
$$;

reset role;

rollback;
