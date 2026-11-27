-- Run against a migrated database:
--   psql "$SUPABASE_DB_URL" -f supabase/tests/orders_zone_guard.sql
-- Everything rolls back; no catalogue or order rows survive.

begin;

do $$
declare
  v_city text;
  v_hood text;
  v_fee integer;
  v_product uuid;
  v_row_city text;
  v_row_hood text;
  v_row_fee integer;
  v_row_subtotal integer;
  v_row_total integer;
  v_other_city text;
begin
  select city, neighborhood, delivery_fee_fcfa
    into v_city, v_hood, v_fee
    from public.delivery_zones
   order by city, neighborhood
   limit 1;

  select id into v_product from public.gas_products order by sort_order limit 1;

  -- Case-insensitive match, canonical spelling stored, client's zero fee
  -- replaced with the zone fee.
  insert into public.orders (
    guest_id, product_id, quantity, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, subtotal_fcfa, delivery_fee_fcfa, total_fcfa,
    customer_phone, payment_method, order_status
  ) values (
    'zone-guard-test', v_product, 1, upper(v_city), upper(v_hood), 'test pin',
    4.148, 9.293, 0, 0, 0, '677000000', 'cash_on_delivery', 'confirming'
  )
  returning city, neighborhood, delivery_fee_fcfa, subtotal_fcfa, total_fcfa
    into v_row_city, v_row_hood, v_row_fee, v_row_subtotal, v_row_total;

  if v_row_city is distinct from v_city or v_row_hood is distinct from v_hood then
    raise exception 'zone guard stored %/% instead of canonical %/%',
      v_row_city, v_row_hood, v_city, v_hood;
  end if;

  if v_row_fee is distinct from v_fee or v_row_fee <= 0 then
    raise exception 'zone guard fee % instead of %', v_row_fee, v_fee;
  end if;

  if v_row_total is distinct from v_row_subtotal + v_row_fee then
    raise exception 'zone guard total % is not subtotal % + fee %',
      v_row_total, v_row_subtotal, v_row_fee;
  end if;

  -- Unknown neighbourhood is rejected.
  begin
    insert into public.orders (
      guest_id, product_id, quantity, city, neighborhood, landmark_note,
      delivery_lat, delivery_lng, customer_phone, payment_method, order_status
    ) values (
      'zone-guard-test', v_product, 1, v_city, 'No Such Quarter', 'test pin',
      4.148, 9.293, '677000000', 'cash_on_delivery', 'confirming'
    );
    raise exception 'unknown neighbourhood was accepted';
  exception
    when sqlstate '22000' then null;
  end;

  -- Out-of-area city with a real neighbourhood is rejected.
  begin
    insert into public.orders (
      guest_id, product_id, quantity, city, neighborhood, landmark_note,
      delivery_lat, delivery_lng, customer_phone, payment_method, order_status
    ) values (
      'zone-guard-test', v_product, 1, 'Douala', v_hood, 'test pin',
      4.148, 9.293, '677000000', 'cash_on_delivery', 'confirming'
    );
    raise exception 'out-of-area city was accepted';
  exception
    when sqlstate '22000' then null;
  end;

  -- A real neighbourhood paired with the wrong service city is rejected.
  select city into v_other_city
    from public.delivery_zones
   where lower(city) <> lower(v_city)
   limit 1;

  if v_other_city is not null then
    begin
      insert into public.orders (
        guest_id, product_id, quantity, city, neighborhood, landmark_note,
        delivery_lat, delivery_lng, customer_phone, payment_method, order_status
      ) values (
        'zone-guard-test', v_product, 1, v_other_city, v_hood, 'test pin',
        4.148, 9.293, '677000000', 'cash_on_delivery', 'confirming'
      );
      raise exception 'mismatched city/neighbourhood was accepted';
    exception
      when sqlstate '22000' then null;
    end;
  end if;
end;
$$;

rollback;
