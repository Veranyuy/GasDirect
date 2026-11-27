-- Accessory stock: decrement on order insert, reject oversell, restock on cancel.
--
-- Run this whole file in the Supabase SQL editor (or `psql`). It works inside a
-- transaction and rolls everything back, so it is safe against the live data.
--
-- The atomic guarantee itself comes from the conditional UPDATE in
-- `public.orders_apply_stock()`: two concurrent inserts for the last unit
-- serialize on the shop_items row, the loser matches 0 rows, raises 22000 and
-- its order insert is rolled back. This script covers the deterministic paths.

begin;

do $$
declare
  v_item public.shop_items;
  v_order uuid;
  v_stock integer;
  v_rejected boolean := false;
begin
  select * into v_item
    from public.shop_items
   where name_en = 'Reinforced Gas Hose Pipe';

  if v_item.id is null then
    raise exception 'seed item missing';
  end if;

  -- 1. A normal order takes two hoses off the shelf.
  insert into public.orders (
    guest_id, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, quantity, customer_phone, payment_method, order_status,
    accessory_items
  ) values (
    'stock-test', 'Buea', 'Molyko', 'stock test',
    4.148, 9.293, 0, '677000000', 'cash', 'confirming',
    jsonb_build_array(jsonb_build_object('item_id', v_item.id, 'quantity', 2))
  ) returning id into v_order;

  select stock_qty into v_stock from public.shop_items where id = v_item.id;
  if v_stock <> v_item.stock_qty - 2 then
    raise exception 'expected % left, got %', v_item.stock_qty - 2, v_stock;
  end if;

  -- 2. Cancelling the order puts them back.
  update public.orders set order_status = 'cancelled' where id = v_order;

  select stock_qty into v_stock from public.shop_items where id = v_item.id;
  if v_stock <> v_item.stock_qty then
    raise exception 'expected restock to %, got %', v_item.stock_qty, v_stock;
  end if;

  -- 3. Asking for more than is on the shelf is rejected (22000).
  begin
    insert into public.orders (
      guest_id, city, neighborhood, landmark_note,
      delivery_lat, delivery_lng, quantity, customer_phone, payment_method, order_status,
      accessory_items
    ) values (
      'stock-test', 'Buea', 'Molyko', 'stock test',
      4.148, 9.293, 0, '677000000', 'cash', 'confirming',
      jsonb_build_array(
        jsonb_build_object('item_id', v_item.id, 'quantity', v_item.stock_qty + 1)
      )
    );
    raise exception 'oversell was accepted';
  exception
    when sqlstate '22000' then
      v_rejected := true;
  end;

  if not v_rejected then
    raise exception 'oversell was not rejected';
  end if;

  raise notice 'accessory stock checks passed';
end $$;

rollback;
