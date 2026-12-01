-- Depot accept/decline: an incoming order is answered once, by the approved
-- depot that owns it (or an admin), and the customer reads the reason.
--
-- Run this whole file in the Supabase SQL editor (or `psql`). It works inside a
-- transaction and rolls everything back, so it is safe against live data.

begin;

do $$
declare
  v_depot uuid;
  v_owner uuid := gen_random_uuid();
  v_other uuid := gen_random_uuid();
  v_city text;
  v_hood text;
  v_product uuid;
  v_order uuid;
  v_second uuid;
  v_refused boolean;
  v_row public.orders;
begin
  select d.id into v_depot
    from public.distributors d
   where d.approval_status = 'approved'
   order by d.created_at
   limit 1;

  select z.city, z.neighborhood into v_city, v_hood
    from public.delivery_zones z
   where z.distributor_id = v_depot
   limit 1;

  select p.id into v_product
    from public.gas_products p
   where p.distributor_id = v_depot
   limit 1;

  if v_depot is null or v_city is null or v_product is null then
    raise exception 'seed depot/zone/cylinder missing';
  end if;

  -- The test account owns the depots it answers for; everything rolls back.
  insert into auth.users (id, email) values (v_owner, 'depot-answer@example.test');
  insert into auth.users (id, email) values (v_other, 'not-a-depot@example.test');
  update public.distributors
     set owner_user_id = v_owner
   where id = v_depot;

  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_owner, 'role', 'authenticated')::text,
    true
  );

  -- A checkout order waits in `confirming`; even a client asking for
  -- `confirmed` lands unanswered.
  insert into public.orders (
    customer_id, distributor_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, product_id, quantity, customer_phone,
    payment_method, order_status
  ) values (
    v_owner, v_depot, v_city, v_hood, 'answer test', 4.148, 9.293, v_product, 1,
    '677000010', 'cash_on_delivery', 'confirmed'
  ) returning id into v_order;

  select * into v_row from public.orders where id = v_order;
  if v_row.order_status is distinct from 'confirming' then
    raise exception 'a client insert skipped the depot answer (%)',
      v_row.order_status;
  end if;

  -- 1. The owning depot accepts, exactly once.
  if not public.accept_depot_order(v_order) then
    raise exception 'accept_depot_order returned false';
  end if;

  select * into v_row from public.orders where id = v_order;
  if v_row.order_status is distinct from 'confirmed' then
    raise exception 'accept left the order in %', v_row.order_status;
  end if;

  v_refused := false;
  begin
    perform public.accept_depot_order(v_order);
    raise exception 'a second accept was allowed';
  exception
    when sqlstate '22000' then v_refused := true;
  end;
  if not v_refused then
    raise exception 'a second accept was not refused';
  end if;

  -- 2. A customer may still call off an accepted order, before pickup.
  if not public.cancel_order(v_order) then
    raise exception 'cancel_order refused an accepted order';
  end if;
  select * into v_row from public.orders where id = v_order;
  if v_row.order_status is distinct from 'cancelled' then
    raise exception 'cancel after accept left the order in %',
      v_row.order_status;
  end if;

  -- 3. Someone who owns no depot cannot answer one.
  insert into public.orders (
    distributor_id, city, neighborhood, landmark_note, delivery_lat,
    delivery_lng, product_id, quantity, customer_phone, payment_method,
    order_status
  ) values (
    v_depot, v_city, v_hood, 'answer test 2', 4.148, 9.293, v_product, 1,
    '677000011', 'cash_on_delivery', 'confirming'
  ) returning id into v_second;

  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_other, 'role', 'authenticated')::text,
    true
  );

  v_refused := false;
  begin
    perform public.accept_depot_order(v_second);
    raise exception 'a non-owner accepted another depot''s order';
  exception
    when sqlstate '42501' then v_refused := true;
  end;
  if not v_refused then
    raise exception 'non-owner accept was not refused';
  end if;

  v_refused := false;
  begin
    perform public.decline_depot_order(v_second, 'no_rider', null);
    raise exception 'a non-owner declined another depot''s order';
  exception
    when sqlstate '42501' then v_refused := true;
  end;
  if not v_refused then
    raise exception 'non-owner decline was not refused';
  end if;

  select * into v_row from public.orders where id = v_second;
  if v_row.order_status is distinct from 'confirming'
     or v_row.decline_code is not null then
    raise exception 'a refused answer still changed the order (%/%)',
      v_row.order_status, v_row.decline_code;
  end if;

  -- 4. The owner declines with a preset reason; no note is needed.
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_owner, 'role', 'authenticated')::text,
    true
  );

  if not public.decline_depot_order(v_second, 'out_of_stock', null) then
    raise exception 'decline_depot_order returned false';
  end if;

  select * into v_row from public.orders where id = v_second;
  if v_row.order_status is distinct from 'cancelled'
     or v_row.decline_code is distinct from 'out_of_stock'
     or v_row.declined_at is null
     or v_row.declined_by is distinct from v_owner then
    raise exception 'decline stored %/%/% instead of cancelled/out_of_stock/owner',
      v_row.order_status, v_row.decline_code, v_row.declined_by;
  end if;

  -- 5. `other` without words is refused, and the order stays waiting.
  insert into public.orders (
    distributor_id, city, neighborhood, landmark_note, delivery_lat,
    delivery_lng, product_id, quantity, customer_phone, payment_method,
    order_status
  ) values (
    v_depot, v_city, v_hood, 'answer test 3', 4.148, 9.293, v_product, 1,
    '677000012', 'cash_on_delivery', 'confirming'
  ) returning id into v_order;

  v_refused := false;
  begin
    perform public.decline_depot_order(v_order, 'other', '  ');
    raise exception 'an empty "other" reason was accepted';
  exception
    when sqlstate '22000' then v_refused := true;
  end;
  if not v_refused then
    raise exception 'empty "other" reason was not refused';
  end if;

  -- 6. A written reason is stored for the customer to read.
  perform public.decline_depot_order(
    v_order,
    'other',
    'Only 6 kg bottles left in this brand'
  );
  select * into v_row from public.orders where id = v_order;
  if v_row.decline_note is distinct from 'Only 6 kg bottles left in this brand' then
    raise exception 'the decline note was not stored (%)', v_row.decline_note;
  end if;

  -- 7. A direct client update cannot write or clear the answer: the flow guard
  -- pins those columns to what the RPC stored.
  update public.orders
     set decline_code = null,
         decline_note = null,
         declined_at = null,
         declined_by = null
   where id = v_second;

  select * into v_row from public.orders where id = v_second;
  if v_row.decline_code is distinct from 'out_of_stock' then
    raise exception 'a client cleared the decline reason';
  end if;

  -- 8. An unknown reason code never reaches the row.
  insert into public.orders (
    distributor_id, city, neighborhood, landmark_note, delivery_lat,
    delivery_lng, product_id, quantity, customer_phone, payment_method,
    order_status
  ) values (
    v_depot, v_city, v_hood, 'answer test 4', 4.148, 9.293, v_product, 1,
    '677000013', 'cash_on_delivery', 'confirming'
  ) returning id into v_order;

  v_refused := false;
  begin
    perform public.decline_depot_order(v_order, 'too_busy', null);
    raise exception 'an unknown decline code was accepted';
  exception
    when sqlstate '22000' then v_refused := true;
  end;
  if not v_refused then
    raise exception 'unknown decline code was not refused';
  end if;
end;
$$;

rollback;
