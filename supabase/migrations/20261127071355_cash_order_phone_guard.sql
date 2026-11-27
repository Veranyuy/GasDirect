-- A cash order without a contact number is unrecoverable.
--
-- Checkout already blocks an empty contact number, but the checkout screen is
-- not the only way in: anything holding the publishable key could POST an order
-- with an empty `customer_phone`. Recovery matches on that number, so such an
-- order could never be claimed back by its customer - and it would reach the
-- dispatch board with no way to call ahead.
--
-- The insert guard now refuses it at the database. Wallet orders are untouched:
-- their number lives in the mobile-money flow, so they may still be sent with
-- an empty contact number. `cash` is the legacy id for the same method and is
-- rejected identically.

create or replace function public.orders_guard_insert()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_price integer := 0;
  v_accessory_total integer := 0;
  v_zone public.delivery_zones;
  v_is_client boolean := coalesce(auth.role(), '') in ('anon', 'authenticated');
begin
  if new.payment_method in ('cash', 'cash_on_delivery')
     and btrim(coalesce(new.customer_phone, '')) = '' then
    raise exception 'cash orders need a customer contact number'
      using errcode = '22000';
  end if;

  if new.product_id is not null then
    select p.refill_price_fcfa into v_price
      from public.gas_products p
     where p.id = new.product_id;

    if v_price is null then
      raise exception 'unknown gas product' using errcode = '22000';
    end if;
  end if;

  select z.* into v_zone
    from public.delivery_zones z
   where lower(btrim(z.city)) = lower(btrim(new.city))
     and lower(btrim(z.neighborhood)) = lower(btrim(new.neighborhood))
     and lower(btrim(z.city)) in ('buea', 'limbe')
   limit 1;

  if not found then
    raise exception
      'delivery address is outside the Buea & Limbe service area'
      using errcode = '22000';
  end if;

  -- Store the canonical catalogue spelling, not the client's casing.
  new.city := v_zone.city;
  new.neighborhood := v_zone.neighborhood;

  new.accessory_items := app_private.sanitize_accessory_items(new.accessory_items);

  select coalesce(sum((line->>'total_fcfa')::integer), 0)
    into v_accessory_total
    from jsonb_array_elements(new.accessory_items) as line;

  if new.product_id is null then
    if v_accessory_total <= 0 then
      raise exception 'order needs a cylinder refill or an accessory' using errcode = '22000';
    end if;
    new.quantity := 0;
  else
    new.quantity := greatest(coalesce(new.quantity, 1), 1);
  end if;

  new.subtotal_fcfa := v_price * new.quantity + v_accessory_total;
  new.delivery_fee_fcfa := v_zone.delivery_fee_fcfa;
  new.total_fcfa := new.subtotal_fcfa + new.delivery_fee_fcfa;
  new.order_type := case when new.product_id is null then 'accessories' else 'refill' end;

  if v_is_client then
    new.payment_status := 'pending';
  end if;

  return new;
end;
$$;

revoke all on function public.orders_guard_insert()
  from public, anon, authenticated;

comment on function public.orders_guard_insert() is
  'Server-side pricing, service-area fee, accessory snapshot and cash contact-number guard for new orders.';
