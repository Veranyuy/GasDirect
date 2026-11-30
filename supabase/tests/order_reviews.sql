-- Post-delivery reviews: ownership, the delivered window, one review per order
-- and the averages the depot and rider show.
--
-- Run this whole file in the Supabase SQL editor (or `psql`). It works inside a
-- transaction and rolls everything back, so it is safe against live data.

begin;

do $$
declare
  v_depot uuid;
  v_rider uuid;
  v_product uuid;
  v_city text;
  v_neighborhood text;
  v_order uuid;
  v_rating numeric;
  v_count integer;
  v_refused boolean;
begin
  -- The RPC reads ownership from the request headers, exactly like the RLS
  -- policies; local GUC changes make that header available to this session.
  perform set_config('request.headers', '{"x-guest-id":"review-test"}', true);

  select d.id into v_depot
    from public.distributors d
   where d.approval_status = 'approved'
   order by d.created_at
   limit 1;

  select z.city, z.neighborhood into v_city, v_neighborhood
    from public.delivery_zones z
   where z.distributor_id = v_depot
   limit 1;

  select r.id into v_rider
    from public.riders r
   where r.distributor_id = v_depot
   limit 1;

  select p.id into v_product
    from public.gas_products p
   where p.distributor_id = v_depot
   limit 1;

  if v_depot is null or v_city is null or v_rider is null or v_product is null then
    raise exception 'seed depot/zone/rider/cylinder missing';
  end if;

  insert into public.orders (
    guest_id, distributor_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, product_id, quantity, customer_phone,
    payment_method, order_status, rider_id
  ) values (
    'review-test', v_depot, v_city, v_neighborhood, 'review test',
    4.148, 9.293, v_product, 1, '677000000', 'cash', 'confirming', v_rider
  ) returning id into v_order;

  -- 1. An order that is still on the way cannot be reviewed.
  update public.orders set order_status = 'delivered' where id = v_order;
  update public.orders set order_status = 'en_route' where id = v_order;

  begin
    perform public.submit_order_review(v_order, 4, 5, 'too early');
    raise exception 'an undelivered order was reviewed';
  exception
    when sqlstate '22000' then
      v_refused := true;
  end;

  if not v_refused then
    raise exception 'undelivered order was not refused';
  end if;

  -- 2. Delivered: the review lands and both averages move.
  update public.orders set order_status = 'delivered' where id = v_order;

  if not public.submit_order_review(v_order, 4, 5, '  On time, friendly.  ') then
    raise exception 'submit_order_review returned false';
  end if;

  select rating, review_count into v_rating, v_count
    from public.distributor_ratings
   where distributor_id = v_depot;

  if v_rating <> 4.0 or v_count <> 1 then
    raise exception 'depot average is % over % reviews', v_rating, v_count;
  end if;

  select rating, review_count into v_rating, v_count
    from public.rider_ratings
   where rider_id = v_rider;

  if v_rating <> 5.0 or v_count <> 1 then
    raise exception 'rider average is % over % reviews', v_rating, v_count;
  end if;

  -- A second review of the same order is the database's refusal, not the
  -- app's: `order_id` is unique.
  v_refused := false;
  begin
    perform public.submit_order_review(v_order, 1, 1, 'changed my mind');
    raise exception 'a second review was accepted';
  exception
    when unique_violation then
      v_refused := true;
  end;

  if not v_refused then
    raise exception 'second review was not refused';
  end if;

  select count(*) into v_count
    from public.order_reviews
   where order_id = v_order;

  if v_count <> 1 then
    raise exception 'expected one review, found %', v_count;
  end if;

  -- 3. Another guest cannot review someone else's delivery.
  perform set_config('request.headers', '{"x-guest-id":"someone-else"}', true);

  insert into public.orders (
    guest_id, distributor_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, product_id, quantity, customer_phone,
    payment_method, order_status, rider_id
  ) values (
    'review-test', v_depot, v_city, v_neighborhood, 'review test',
    4.148, 9.293, v_product, 1, '677000000', 'cash', 'delivered', v_rider
  ) returning id into v_order;

  v_refused := false;
  begin
    perform public.submit_order_review(v_order, 5, 5, null);
    raise exception 'a foreign order was reviewed';
  exception
    when sqlstate '42501' then
      v_refused := true;
  end;

  if not v_refused then
    raise exception 'foreign order was not refused';
  end if;

  raise notice 'order review checks passed';
end $$;

rollback;
