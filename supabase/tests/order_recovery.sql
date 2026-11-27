-- Run against a migrated database:
--   psql "$SUPABASE_DB_URL" -f supabase/tests/order_recovery.sql
-- Everything rolls back.

begin;

do $$
declare
  v_order uuid := 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
  v_product uuid;
  v_city text;
  v_hood text;
  v_payload jsonb;
  v_guest text;
  v_count integer;
begin
  select id into v_product from public.gas_products order by sort_order limit 1;
  select city, neighborhood into v_city, v_hood
    from public.delivery_zones order by city, neighborhood limit 1;

  insert into public.orders (
    id, guest_id, product_id, quantity, city, neighborhood,
    landmark_note, delivery_lat, delivery_lng, customer_phone,
    payment_method, order_status
  ) values (
    v_order, 'recovery-old-guest', v_product, 1, v_city, v_hood,
    'recovery test', 4.148, 9.293, '+237 671 23 45 67',
    'cash_on_delivery', 'confirmed'
  );

  perform set_config(
    'request.headers',
    '{"x-guest-id":"recovery-new-guest"}',
    true
  );

  -- Both code and phone match: the order is returned and rebound.
  v_payload := public.lookup_guest_order('GD-AAAAAA', '671 23 45 67');
  if v_payload is null then
    raise exception 'valid recovery returned null';
  end if;
  if v_payload->>'guest_id' <> 'recovery-new-guest' then
    raise exception 'recovery returned guest %', v_payload->>'guest_id';
  end if;
  if v_payload->'product'->>'brand' is null then
    raise exception 'recovery omitted the product snapshot';
  end if;

  select guest_id into v_guest from public.orders where id = v_order;
  if v_guest <> 'recovery-new-guest' then
    raise exception 'order stayed bound to %', v_guest;
  end if;

  -- Recovering an order this install already owns skips the write but still
  -- returns the order.
  v_payload := public.lookup_guest_order('GD-AAAAAA', '671 23 45 67');
  if v_payload is null or v_payload->>'guest_id' <> 'recovery-new-guest' then
    raise exception 'repeat recovery did not return the bound order';
  end if;

  -- Wrong phone and wrong code are indistinguishable nulls.
  if public.lookup_guest_order('GD-AAAAAA', '699 99 99 99') is not null then
    raise exception 'recovery accepted a wrong phone';
  end if;
  if public.lookup_guest_order('GD-BBBBBB', '671 23 45 67') is not null then
    raise exception 'recovery accepted a wrong code';
  end if;

  -- Eight failures from one IP block further attempts, even correct ones.
  insert into app_private.order_lookup_attempts (ip, succeeded, attempted_at)
  select '198.51.100.7', false, now()
    from generate_series(1, 8);

  perform set_config(
    'request.headers',
    '{"x-guest-id":"recovery-new-guest","x-forwarded-for":"198.51.100.7"}',
    true
  );

  if public.lookup_guest_order('GD-AAAAAA', '671 23 45 67') is not null then
    raise exception 'rate limit did not block recovery';
  end if;

  select count(*) into v_count
    from app_private.order_lookup_attempts
   where ip = '198.51.100.7' and succeeded;
  if v_count <> 0 then
    raise exception 'rate-limited lookup was logged as a success';
  end if;
end;
$$;

rollback;
