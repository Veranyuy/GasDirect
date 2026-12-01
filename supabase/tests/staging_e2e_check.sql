-- Staging end-to-end check for the live GazDirect project.
--
-- One production-parity lifecycle plus the isolation rules a marketplace must
-- never break. Every fixture is created inside this transaction and rolled
-- back, so the live database is left exactly as it was found:
--
--   depot profile, logo/photo metadata, shop item photo gallery, cylinder and
--   zone pricing
--     → guest order (server-priced) → depot accept → dispatch assigns rider
--     → rider pickup → en route → arrived → delivered (cash settled)
--     → rider cash handover and rider_cash_day() → customer review
--     → support ticket
--   and the reverse checks: guest B cannot read guest A's order or ticket,
--   depot A cannot read, accept or decline depot B's order.
--
-- Run it in the Supabase SQL editor or with psql against the project:
--
--   psql "$DATABASE_URL" -f supabase/tests/staging_e2e_check.sql
--
-- Any failed assertion raises and the trailing rollback still leaves no rows.
-- A clean run prints `staging e2e: all checks passed`.

begin;

do $$
declare
  v_owner_a uuid := '7e2e0000-0000-4000-8000-0000000000a1';
  v_owner_b uuid := '7e2e0000-0000-4000-8000-0000000000a2';
  v_rider_user uuid := '7e2e0000-0000-4000-8000-0000000000a3';
  v_depot_a uuid := '7e2e0000-0000-4000-8000-0000000000b1';
  v_depot_b uuid := '7e2e0000-0000-4000-8000-0000000000b2';
  v_product_a uuid := '7e2e0000-0000-4000-8000-0000000000c1';
  v_product_b uuid := '7e2e0000-0000-4000-8000-0000000000c2';
  v_zone_a uuid := '7e2e0000-0000-4000-8000-0000000000d1';
  v_zone_b uuid := '7e2e0000-0000-4000-8000-0000000000d2';
  v_rider uuid := '7e2e0000-0000-4000-8000-0000000000e1';
  v_shop uuid := '7e2e0000-0000-4000-8000-0000000000e2';
  v_dispatch uuid := '7e2e0000-0000-4000-8000-0000000000f1';
  v_guest_a text := 'staging-e2e-guest-a';
  v_guest_b text := 'staging-e2e-guest-b';
  v_order_a uuid;
  v_order_b uuid;
  v_ticket_a uuid;
  v_ticket_b uuid;
  v_row public.orders%rowtype;
  v_text text;
  v_status text;
  v_num numeric;
  v_int integer;
  v_due integer;
  v_handed integer;
  v_variance integer;
  v_refused boolean;
begin
  ---------------------------------------------------------------------------
  -- Fixtures: two depots, their catalogues, one approved rider
  ---------------------------------------------------------------------------
  insert into auth.users (id, email) values
    (v_owner_a, 'staging-owner-a@example.test'),
    (v_owner_b, 'staging-owner-b@example.test'),
    (v_rider_user, 'staging-rider@example.test');

  insert into public.distributors (
    id, owner_user_id, business_name, city, neighborhood, depot_address,
    phone, approval_status, is_open, commission_rate
  ) values (
    v_depot_a, v_owner_a, 'Staging Depot A', 'Buea', 'E2E A',
    'Staging road A', '600100001', 'approved', true, 0.05
  ), (
    v_depot_b, v_owner_b, 'Staging Depot B', 'Buea', 'E2E B',
    'Staging road B', '600100002', 'approved', true, 0.05
  );

  insert into public.gas_products (
    id, distributor_id, brand, weight_kg, refill_price_fcfa, accent_hex,
    is_available, sort_order
  ) values (
    v_product_a, v_depot_a, 'Staging Gas A', 12.5, 7900, '#1C6DD0', true, 901
  ), (
    v_product_b, v_depot_b, 'Staging Gas B', 6, 5000, '#1C6DD0', true, 902
  );

  insert into public.delivery_zones (
    id, distributor_id, city, neighborhood, delivery_fee_fcfa, latitude, longitude
  ) values (
    v_zone_a, v_depot_a, 'Buea', 'E2E A', 900, 4.148, 9.293
  ), (
    v_zone_b, v_depot_b, 'Buea', 'E2E B', 800, 4.148, 9.293
  );

  insert into public.riders (
    id, user_id, distributor_id, full_name, phone, bike_plate, plate_number,
    city, approval_status, uses_app, is_online
  ) values (
    v_rider, v_rider_user, v_depot_a, 'Staging Rider', '600100003',
    'STG 001', 'STG 001', 'Buea', 'approved', true, true
  );

  insert into app_private.dispatch_sessions (token, expires_at)
  values (v_dispatch, now() + interval '1 hour');

  ---------------------------------------------------------------------------
  -- Depot profile, photo metadata, item photo gallery and pricing
  ---------------------------------------------------------------------------
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_owner_a, 'role', 'authenticated')::text,
    true
  );
  perform set_config('request.headers', '{}', true);
  set local role authenticated;

  update public.distributors
     set logo_url = 'https://example.test/staging-depot-a.jpg'
   where id = v_depot_a;
  get diagnostics v_int = row_count;
  if v_int <> 1 then
    raise exception 'the depot owner could not update the depot profile';
  end if;

  update public.gas_products
     set refill_price_fcfa = 8000
   where id = v_product_a;
  get diagnostics v_int = row_count;
  if v_int <> 1 then
    raise exception 'the depot owner could not price a cylinder';
  end if;

  update public.delivery_zones
     set delivery_fee_fcfa = 950
   where id = v_zone_a;
  get diagnostics v_int = row_count;
  if v_int <> 1 then
    raise exception 'the depot owner could not price a zone';
  end if;

  insert into public.shop_items (
    id, distributor_id, name_en, name_fr, category, price_fcfa, stock_qty,
    is_available, image_url
  ) values (
    v_shop, v_depot_a, 'Staging Hose', 'Tuyau Staging', 'accessories',
    1500, 5, true, 'https://example.test/staging-hose.jpg'
  );

  reset role;

  select count(*) into v_int
    from public.shop_items
   where id = v_shop
     and image_urls ? 'https://example.test/staging-hose.jpg';
  if v_int <> 1 then
    raise exception 'the shop item photo gallery was not synced';
  end if;

  ---------------------------------------------------------------------------
  -- Guest A places an order: the server prices it from the depot's rows
  ---------------------------------------------------------------------------
  perform set_config(
    'request.headers',
    json_build_object('x-guest-id', v_guest_a)::text,
    true
  );
  perform set_config(
    'request.jwt.claims',
    json_build_object('role', 'anon')::text,
    true
  );
  set local role anon;

  insert into public.orders (
    guest_id, distributor_id, product_id, quantity, city, neighborhood,
    landmark_note, delivery_lat, delivery_lng, customer_phone, payment_method
  ) values (
    v_guest_a, v_depot_a, v_product_a, 1, 'Buea', 'E2E A',
    'Staging end-to-end order', 4.148, 9.293, '677000001',
    'cash_on_delivery'
  ) returning * into v_row;

  reset role;

  if v_row.order_status is distinct from 'confirming' then
    raise exception 'a new order did not wait for its depot (%)',
      v_row.order_status;
  end if;
  if v_row.subtotal_fcfa <> 8000
     or v_row.delivery_fee_fcfa <> 950
     or v_row.total_fcfa <> 8950 then
    raise exception 'server pricing is % + % = % (expected 8000 + 950 = 8950)',
      v_row.subtotal_fcfa, v_row.delivery_fee_fcfa, v_row.total_fcfa;
  end if;
  if v_row.distributor_id is distinct from v_depot_a then
    raise exception 'the order did not keep its depot';
  end if;
  v_order_a := v_row.id;

  ---------------------------------------------------------------------------
  -- Depot accepts, dispatch assigns the rider
  ---------------------------------------------------------------------------
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_owner_a, 'role', 'authenticated')::text,
    true
  );
  set local role authenticated;
  if not public.accept_depot_order(v_order_a) then
    raise exception 'accept_depot_order returned false';
  end if;
  reset role;

  select * into v_row from public.orders where id = v_order_a;
  if v_row.order_status is distinct from 'confirmed' then
    raise exception 'the accepted order is % instead of confirmed',
      v_row.order_status;
  end if;

  perform set_config(
    'request.headers',
    json_build_object('x-dispatch-token', v_dispatch::text)::text,
    true
  );
  perform set_config(
    'request.jwt.claims',
    json_build_object('role', 'anon')::text,
    true
  );
  set local role anon;

  update public.orders
     set rider_id = v_rider
   where id = v_order_a
     and order_status = 'confirmed';
  get diagnostics v_int = row_count;
  reset role;

  if v_int <> 1 then
    raise exception 'the dispatch session could not assign the rider';
  end if;

  ---------------------------------------------------------------------------
  -- Rider moves the delivery: pickup → en route → arrived → delivered
  ---------------------------------------------------------------------------
  perform set_config('request.headers', '{}', true);
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_rider_user, 'role', 'authenticated')::text,
    true
  );
  set local role authenticated;

  foreach v_status in array array['picked_up', 'en_route', 'arrived', 'delivered']
  loop
    update public.orders
       set order_status = v_status
     where id = v_order_a;
    get diagnostics v_int = row_count;
    if v_int <> 1 then
      raise exception 'the rider step % did not land', v_status;
    end if;
  end loop;

  reset role;

  select * into v_row from public.orders where id = v_order_a;
  if v_row.order_status is distinct from 'delivered' then
    raise exception 'the order did not reach delivered (%)', v_row.order_status;
  end if;
  if v_row.payment_status is distinct from 'paid' then
    raise exception 'cash was not settled on delivery (%)', v_row.payment_status;
  end if;
  if v_row.delivered_at is null then
    raise exception 'delivered_at was not stamped';
  end if;

  ---------------------------------------------------------------------------
  -- Cash reconciliation: rider files the handover, the day reads back
  ---------------------------------------------------------------------------
  set local role authenticated;

  insert into public.cash_handovers (rider_id, business_date, amount_fcfa)
  values (
    v_rider,
    (now() at time zone 'Africa/Douala')::date,
    v_row.total_fcfa
  );

  select cash_due_fcfa, handed_over_fcfa, variance_fcfa
    into v_due, v_handed, v_variance
    from public.rider_cash_day();

  reset role;

  if v_due <> 8950 or v_handed <> 8950 or v_variance <> 0 then
    raise exception 'cash day reads due=% handed=% variance=% (expected 8950/8950/0)',
      v_due, v_handed, v_variance;
  end if;

  select count(*) into v_int
    from public.cash_handovers
   where rider_id = v_rider
     and order_count = 1
     and distributor_id = v_depot_a;
  if v_int <> 1 then
    raise exception 'the handover did not snapshot the depot and order count';
  end if;

  ---------------------------------------------------------------------------
  -- Guest review and support ticket on the delivered order
  ---------------------------------------------------------------------------
  perform set_config(
    'request.headers',
    json_build_object('x-guest-id', v_guest_a)::text,
    true
  );
  perform set_config(
    'request.jwt.claims',
    json_build_object('role', 'anon')::text,
    true
  );
  set local role anon;

  if not public.submit_order_review(v_order_a, 5, 5, 'Staging E2E review') then
    raise exception 'submit_order_review returned false';
  end if;

  insert into public.support_tickets (
    order_id, category, notes, customer_name, customer_phone
  ) values (
    v_order_a, 'delayed', 'Staging E2E support ticket', 'Staging Guest',
    '677000001'
  ) returning id into v_ticket_a;

  reset role;

  select rating, review_count into v_num, v_int
    from public.distributor_ratings
   where distributor_id = v_depot_a;
  if v_num <> 5 or v_int <> 1 then
    raise exception 'the depot rating is % over % reviews', v_num, v_int;
  end if;

  select rating, review_count into v_num, v_int
    from public.rider_ratings
   where rider_id = v_rider;
  if v_num <> 5 or v_int <> 1 then
    raise exception 'the rider rating is % over % reviews', v_num, v_int;
  end if;

  select order_code into v_text
    from public.support_tickets
   where id = v_ticket_a;
  if v_text is null or v_text not like 'GD-%' then
    raise exception 'the ticket did not snapshot its order code';
  end if;

  select count(*) into v_int
    from public.support_tickets
   where id = v_ticket_a
     and guest_id = v_guest_a
     and distributor_id = v_depot_a
     and depot_name = 'Staging Depot A'
     and status = 'open';
  if v_int <> 1 then
    raise exception 'the ticket did not snapshot its guest, depot or status';
  end if;

  ---------------------------------------------------------------------------
  -- A second depot and guest for the isolation checks
  ---------------------------------------------------------------------------
  perform set_config(
    'request.headers',
    json_build_object('x-guest-id', v_guest_b)::text,
    true
  );
  perform set_config(
    'request.jwt.claims',
    json_build_object('role', 'anon')::text,
    true
  );
  set local role anon;

  insert into public.orders (
    guest_id, distributor_id, product_id, quantity, city, neighborhood,
    landmark_note, delivery_lat, delivery_lng, customer_phone, payment_method
  ) values (
    v_guest_b, v_depot_b, v_product_b, 1, 'Buea', 'E2E B',
    'Staging isolation order', 4.148, 9.293, '677000002',
    'cash_on_delivery'
  ) returning id into v_order_b;

  insert into public.support_tickets (order_id, category, notes)
  values (v_order_b, 'other', 'Staging isolation ticket')
  returning id into v_ticket_b;

  -- Guest B sees their own rows...
  select count(*) into v_int from public.orders where id = v_order_b;
  if v_int <> 1 then
    raise exception 'guest B cannot read their own order';
  end if;
  select count(*) into v_int
    from public.support_tickets where id = v_ticket_b;
  if v_int <> 1 then
    raise exception 'guest B cannot read their own ticket';
  end if;

  -- ...but never guest A's.
  select count(*) into v_int from public.orders where id = v_order_a;
  if v_int <> 0 then
    raise exception 'guest B read guest A''s order';
  end if;
  select count(*) into v_int
    from public.support_tickets where id = v_ticket_a;
  if v_int <> 0 then
    raise exception 'guest B read guest A''s support ticket';
  end if;

  reset role;

  -- Depot A reads its own orders and not depot B's.
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_owner_a, 'role', 'authenticated')::text,
    true
  );
  perform set_config('request.headers', '{}', true);
  set local role authenticated;

  select count(*) into v_int from public.orders where id = v_order_a;
  if v_int <> 1 then
    raise exception 'depot A cannot read its own order';
  end if;
  select count(*) into v_int from public.orders where id = v_order_b;
  if v_int <> 0 then
    raise exception 'depot A read depot B''s order';
  end if;

  -- Depot A cannot answer depot B's order, and the refusal changes nothing.
  v_refused := false;
  begin
    perform public.accept_depot_order(v_order_b);
    raise exception 'depot A accepted depot B''s order';
  exception
    when sqlstate '42501' then
      v_refused := true;
  end;
  if not v_refused then
    raise exception 'depot A was not refused an accept on depot B''s order';
  end if;

  v_refused := false;
  begin
    perform public.decline_depot_order(v_order_b, 'no_rider', null);
    raise exception 'depot A declined depot B''s order';
  exception
    when sqlstate '42501' then
      v_refused := true;
  end;
  if not v_refused then
    raise exception 'depot A was not refused a decline on depot B''s order';
  end if;

  reset role;

  select order_status, decline_code into v_status, v_text
    from public.orders where id = v_order_b;
  if v_status is distinct from 'confirming' or v_text is not null then
    raise exception 'a foreign depot answer changed the order (%/%)',
      v_status, v_text;
  end if;

  raise notice 'staging e2e: all checks passed';
end $$;

select json_build_object(
  'check', 'staging e2e lifecycle and RLS isolation',
  'result', 'passed'
) as staging_e2e;

rollback;
