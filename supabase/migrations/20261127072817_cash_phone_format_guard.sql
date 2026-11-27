-- A cash order needs a contact number that can actually be dialled.
--
-- The first version of this guard only rejected an empty string, so a one-digit
-- number passed and the order stayed unrecoverable: `lookup_guest_order` matches
-- on the last 9 digits of the stored phone, and dispatch needs a number it can
-- call. The check now mirrors the client's `PaymentPhone.isCameroonNumber`:
-- strip punctuation and a +237 / 00237 country prefix, then require exactly
-- 9 digits starting with 6 (a Cameroonian mobile number).
--
-- Wallet orders remain untouched: their number lives in the mobile-money flow.
-- The stored value is not rewritten - the client already sends digits, and
-- recovery normalises whatever shape arrives.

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
  v_phone_digits text;
  v_is_client boolean := coalesce(auth.role(), '') in ('anon', 'authenticated');
begin
  if new.payment_method in ('cash', 'cash_on_delivery') then
    v_phone_digits := regexp_replace(
      coalesce(new.customer_phone, ''),
      '[^0-9]',
      '',
      'g'
    );

    if v_phone_digits like '00237%' then
      v_phone_digits := substr(v_phone_digits, 6);
    elsif v_phone_digits like '237%' and length(v_phone_digits) > 9 then
      v_phone_digits := substr(v_phone_digits, 4);
    end if;

    if length(v_phone_digits) <> 9 or left(v_phone_digits, 1) <> '6' then
      raise exception 'cash orders need a valid 9-digit Cameroon contact number'
        using errcode = '22000';
    end if;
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
