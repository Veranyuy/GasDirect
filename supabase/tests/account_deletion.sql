-- Account deletion: the signed-in customer removes their own orders, reviews
-- and auth user; a delivery in progress, a team account or a missing session
-- is refused instead.
--
-- Run this whole file in the Supabase SQL editor (or `psql`). It works inside a
-- transaction and rolls everything back, so it is safe against live data.

begin;

do $$
declare
  v_uid uuid := gen_random_uuid();
  v_email text := 'delete-me@example.test';
  v_admin_uid uuid := gen_random_uuid();
  v_admin_email text := 'delete-admin@example.test';
  v_depot uuid;
  v_product uuid;
  v_city text;
  v_neighborhood text;
  v_delivered uuid;
  v_active uuid;
  v_left integer;
  v_refused boolean;
begin
  select d.id into v_depot
    from public.distributors d
   where d.approval_status = 'approved'
   order by d.created_at
   limit 1;

  select z.city, z.neighborhood into v_city, v_neighborhood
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

  -- 1. Without a session there is no account to delete.
  perform set_config('request.jwt.claims', '', true);

  v_refused := false;
  begin
    perform public.delete_my_account();
    raise exception 'a signed-out deletion was accepted';
  exception
    when sqlstate '42501' then
      v_refused := true;
  end;

  if not v_refused then
    raise exception 'signed-out deletion was not refused';
  end if;

  insert into auth.users (id, email) values (v_uid, v_email);

  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_uid, 'role', 'authenticated', 'email', v_email)
      ::text,
    true
  );

  -- One delivered order (reviewed) and one still on the road.
  insert into public.orders (
    customer_id, distributor_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, product_id, quantity, customer_phone,
    payment_method, order_status
  ) values (
    v_uid, v_depot, v_city, v_neighborhood, 'delete test',
    4.148, 9.293, v_product, 1, '677000001', 'cash', 'delivered'
  ) returning id into v_delivered;

  if not public.submit_order_review(v_delivered, 5, null, 'leaving') then
    raise exception 'submit_order_review returned false';
  end if;

  insert into public.orders (
    customer_id, distributor_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, product_id, quantity, customer_phone,
    payment_method, order_status
  ) values (
    v_uid, v_depot, v_city, v_neighborhood, 'delete test',
    4.148, 9.293, v_product, 1, '677000001', 'cash', 'confirming'
  ) returning id into v_active;

  -- 2. A delivery still on the road keeps the account and its contact.
  v_refused := false;
  begin
    perform public.delete_my_account();
    raise exception 'an account with an active delivery was deleted';
  exception
    when sqlstate '22000' then
      v_refused := true;
  end;

  if not v_refused then
    raise exception 'active delivery was not refused';
  end if;

  select count(*) into v_left from auth.users where id = v_uid;
  if v_left <> 1 then
    raise exception 'the refused account was deleted anyway';
  end if;

  -- 3. Cancelling the last delivery lets the account go; orders, reviews and
  --    the auth user all leave together.
  perform public.cancel_order(v_active);

  if not public.delete_my_account() then
    raise exception 'delete_my_account returned false';
  end if;

  select count(*) into v_left from auth.users where id = v_uid;
  if v_left <> 0 then
    raise exception 'the auth user survived deletion';
  end if;

  select count(*) into v_left from public.orders where customer_id = v_uid;
  if v_left <> 0 then
    raise exception '% orders survived deletion', v_left;
  end if;

  select count(*) into v_left
    from public.order_reviews
   where order_id = v_delivered;
  if v_left <> 0 then
    raise exception 'the review survived deletion';
  end if;

  select count(*) into v_left
    from public.distributor_ratings
   where distributor_id = v_depot;
  if v_left <> 0 then
    raise exception 'the depot average did not drop with the review';
  end if;

  -- 4. A stale session for an account that is already gone still ends cleanly.
  if not public.delete_my_account() then
    raise exception 'deleting an already-deleted account did not answer true';
  end if;

  -- 5. A team account cannot close itself from the app.
  insert into auth.users (id, email) values (v_admin_uid, v_admin_email);
  insert into public.admin_users (email, role, is_active)
  values (v_admin_email, 'admin', true);

  perform set_config(
    'request.jwt.claims',
    json_build_object(
      'sub', v_admin_uid, 'role', 'authenticated', 'email', v_admin_email
    )::text,
    true
  );

  v_refused := false;
  begin
    perform public.delete_my_account();
    raise exception 'an admin account deleted itself';
  exception
    when sqlstate '55000' then
      v_refused := true;
  end;

  if not v_refused then
    raise exception 'admin account was not refused';
  end if;

  select count(*) into v_left from auth.users where id = v_admin_uid;
  if v_left <> 1 then
    raise exception 'the refused admin account was deleted';
  end if;

  raise notice 'account deletion checks passed';
end $$;

rollback;
