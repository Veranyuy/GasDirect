-- Customer cancellation: ownership, the pre-dispatch window and restocking.
--
-- Run this whole file in the Supabase SQL editor (or `psql`). It works inside a
-- transaction and rolls everything back, so it is safe against live data.

begin;

do $$
declare
  v_item public.shop_items;
  v_order uuid;
  v_stock integer;
  v_status text;
  v_refused boolean := false;
begin
  -- The RPC reads ownership from the request headers, exactly like the RLS
  -- policies; local GUC changes make that header available to this session.
  perform set_config('request.headers', '{"x-guest-id":"cancel-test"}', true);

  select * into v_item
    from public.shop_items
   where name_en = 'Reinforced Gas Hose Pipe';

  if v_item.id is null then
    raise exception 'seed item missing';
  end if;

  -- 1. A confirming order reserves two hoses.
  insert into public.orders (
    guest_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, quantity, customer_phone, payment_method, order_status,
    accessory_items
  ) values (
    'cancel-test', 'Buea', 'Molyko', 'cancel test',
    4.148, 9.293, 0, '677000000', 'cash', 'confirming',
    jsonb_build_array(jsonb_build_object('item_id', v_item.id, 'quantity', 2))
  ) returning id into v_order;

  -- 2. The owner cancels it: status flips and the stock comes back.
  if not public.cancel_order(v_order) then
    raise exception 'cancel_order returned false';
  end if;

  select order_status into v_status from public.orders where id = v_order;
  if v_status <> 'cancelled' then
    raise exception 'expected cancelled, got %', v_status;
  end if;

  select stock_qty into v_stock from public.shop_items where id = v_item.id;
  if v_stock <> v_item.stock_qty then
    raise exception 'expected restock to %, got %', v_item.stock_qty, v_stock;
  end if;

  -- 3. A dispatched order cannot be cancelled by the customer.
  insert into public.orders (
    guest_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, quantity, customer_phone, payment_method, order_status,
    accessory_items
  ) values (
    'cancel-test', 'Buea', 'Molyko', 'cancel test',
    4.148, 9.293, 0, '677000000', 'cash', 'confirming',
    jsonb_build_array(jsonb_build_object('item_id', v_item.id, 'quantity', 1))
  ) returning id into v_order;

  update public.orders set order_status = 'picked_up' where id = v_order;

  begin
    perform public.cancel_order(v_order);
    raise exception 'dispatched order was cancelled';
  exception
    when sqlstate '22000' then
      v_refused := true;
  end;

  if not v_refused then
    raise exception 'dispatched order was not refused';
  end if;

  -- 4. Another guest's order is not theirs to cancel.
  perform set_config('request.headers', '{"x-guest-id":"someone-else"}', true);
  insert into public.orders (
    guest_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, quantity, customer_phone, payment_method, order_status,
    accessory_items
  ) values (
    'cancel-test', 'Buea', 'Molyko', 'cancel test',
    4.148, 9.293, 0, '677000000', 'cash', 'confirming',
    jsonb_build_array(jsonb_build_object('item_id', v_item.id, 'quantity', 1))
  ) returning id into v_order;

  begin
    perform public.cancel_order(v_order);
    raise exception 'foreign order was cancelled';
  exception
    when sqlstate '42501' then
      v_refused := true;
  end;

  if not v_refused then
    raise exception 'foreign order was not refused';
  end if;

  raise notice 'customer cancel checks passed';
end $$;

rollback;
