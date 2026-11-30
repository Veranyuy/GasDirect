-- ---------------------------------------------------------------------------
-- Customer cancellation: an order can be called off until dispatch starts
-- ---------------------------------------------------------------------------
-- Guests hold no UPDATE policy on `orders`, so the window lives in a
-- SECURITY DEFINER function that proves ownership with the same `x-guest-id`
-- header the read policies use (or the signed-in `auth.uid()`). The row is
-- locked first, so a dispatch advance racing this call cannot slip past the
-- check.
--
-- Accessory stock is put back by the existing `orders_restock_cancelled`
-- trigger when the status flips, so this function only decides *whether* the
-- transition is allowed. `orders_enforce_flow` would accept `cancelled` from
-- `en_route`; customers may not, which is the restriction encoded here.

drop function if exists public.cancel_order(uuid);

create function public.cancel_order(p_order_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_order public.orders;
  v_uid uuid := auth.uid();
begin
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'order not found' using errcode = '22000';
  end if;

  -- Recovered orders still belong to the guest that placed them; the phone
  -- lookup only grants a read.
  if not (
    (
      v_order.guest_id is not null
      and v_order.guest_id = app_private.request_header('x-guest-id')
    )
    or (v_order.customer_id is not null and v_order.customer_id = v_uid)
  ) then
    raise exception 'not your order' using errcode = '42501';
  end if;

  -- `confirming` is where every new order starts; `pending` covers rows
  -- written before dispatch confirmed them.
  if v_order.order_status is null
     or v_order.order_status not in ('pending', 'confirming') then
    raise exception 'order already dispatched' using errcode = '22000';
  end if;

  update public.orders
     set order_status = 'cancelled'
   where id = p_order_id;

  return true;
end;
$$;

revoke all on function public.cancel_order(uuid) from public;
grant execute on function public.cancel_order(uuid) to anon, authenticated;
