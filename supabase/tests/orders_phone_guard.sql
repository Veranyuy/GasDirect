-- Cash orders must carry a contact number recovery can match and dispatch can
-- dial: a usable 9-digit Cameroon mobile number (+237 / 00237 accepted).
--
-- Run against a migrated database:
--   psql "$SUPABASE_DB_URL" -f supabase/tests/orders_phone_guard.sql
-- Everything rolls back.

begin;

do $$
declare
  v_product uuid;
  v_city text;
  v_hood text;
  v_phone text;
  v_bad text;
  v_orders integer;
begin
  select id into v_product from public.gas_products order by sort_order limit 1;
  select city, neighborhood into v_city, v_hood
    from public.delivery_zones order by city, neighborhood limit 1;

  -- Empty, whitespace, too short (including the one-digit case), too long and
  -- a nine-digit number that is not a Cameroonian mobile.
  foreach v_bad in array array[
    '',
    '   ',
    '6',
    '67712345',
    '6771234567',
    '123456789'
  ] loop
    begin
      insert into public.orders (
        guest_id, product_id, quantity, city, neighborhood, landmark_note,
        delivery_lat, delivery_lng, customer_phone, payment_method, order_status
      ) values (
        'phone-guard-test', v_product, 1, v_city, v_hood, 'phone guard',
        4.148, 9.293, v_bad, 'cash_on_delivery', 'confirming'
      );
      raise exception 'cash order with phone % was accepted', quote_literal(v_bad);
    exception
      when sqlstate '22000' then null;
    end;
  end loop;

  -- `cash` is the legacy id for the same method; it is covered too.
  begin
    insert into public.orders (
      guest_id, product_id, quantity, city, neighborhood, landmark_note,
      delivery_lat, delivery_lng, customer_phone, payment_method, order_status
    ) values (
      'phone-guard-test', v_product, 1, v_city, v_hood, 'phone guard',
      4.148, 9.293, '', 'cash', 'confirming'
    );
    raise exception 'legacy cash order without a phone was accepted';
  exception
    when sqlstate '22000' then null;
  end;

  -- Real numbers pass, in the shapes the app and the API send them.
  insert into public.orders (
    guest_id, product_id, quantity, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, customer_phone, payment_method, order_status
  ) values (
    'phone-guard-test', v_product, 1, v_city, v_hood, 'phone guard',
    4.148, 9.293, '677 12 34 56', 'cash_on_delivery', 'confirming'
  ) returning customer_phone into v_phone;

  if v_phone <> '677 12 34 56' then
    raise exception 'valid cash phone was altered to %', v_phone;
  end if;

  foreach v_phone in array array[
    '+237 677 12 34 56',
    '00237677123456',
    '677000000'
  ] loop
    insert into public.orders (
      guest_id, product_id, quantity, city, neighborhood, landmark_note,
      delivery_lat, delivery_lng, customer_phone, payment_method, order_status
    ) values (
      'phone-guard-test', v_product, 1, v_city, v_hood, 'phone guard',
      4.148, 9.293, v_phone, 'cash_on_delivery', 'confirming'
    );
  end loop;

  -- Wallets keep their number in the payment flow, so an empty contact number
  -- is still allowed for them.
  insert into public.orders (
    guest_id, product_id, quantity, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, customer_phone, payment_method, order_status
  ) values (
    'phone-guard-test', v_product, 1, v_city, v_hood, 'phone guard',
    4.148, 9.293, '', 'mtn_momo', 'confirming'
  );

  insert into public.orders (
    guest_id, product_id, quantity, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, customer_phone, payment_method, order_status
  ) values (
    'phone-guard-test', v_product, 1, v_city, v_hood, 'phone guard',
    4.148, 9.293, '', 'orange_money', 'confirming'
  );

  select count(*) into v_orders
    from public.orders
   where guest_id = 'phone-guard-test';
  if v_orders <> 6 then
    raise exception 'expected 6 accepted orders, found %', v_orders;
  end if;
end;
$$;

rollback;
