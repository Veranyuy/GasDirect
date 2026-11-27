-- Guest order recovery after a reinstall or phone switch.
--
-- Matching requires both the short code shown in the app (GD-XXXXXX) and the
-- phone stored on the order. Failures are rate-limited per IP and the RPC
-- returns null for every mismatch, so it cannot be used to enumerate orders.
-- On a match the order is rebound to the caller's current x-guest-id.

create table if not exists app_private.order_lookup_attempts (
  id bigserial primary key,
  ip text not null default 'unknown',
  succeeded boolean not null default false,
  attempted_at timestamptz not null default now()
);

create index if not exists order_lookup_attempts_ip_time_idx
  on app_private.order_lookup_attempts (ip, attempted_at desc);

-- The recovery RPC needs to write guest_id on an order that belongs to an
-- older install. The normal client update trigger freezes that column, so it
-- honours a transaction-local flag that only SECURITY DEFINER code sets.
create or replace function public.orders_enforce_flow()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_old_rank integer := app_private.order_status_rank(old.order_status);
  v_new_rank integer := app_private.order_status_rank(new.order_status);
begin
  if current_setting('app.guest_recovery', true) = 'on' then
    return new;
  end if;

  if current_user not in ('anon', 'authenticated')
     and coalesce(auth.role(), '') not in ('anon', 'authenticated') then
    return new;
  end if;

  new.id := old.id;
  new.customer_id := old.customer_id;
  new.guest_id := old.guest_id;
  new.product_id := old.product_id;
  new.order_type := old.order_type;
  new.quantity := old.quantity;
  new.accessory_items := old.accessory_items;
  new.city := old.city;
  new.neighborhood := old.neighborhood;
  new.landmark_note := old.landmark_note;
  new.delivery_lat := old.delivery_lat;
  new.delivery_lng := old.delivery_lng;
  new.subtotal_fcfa := old.subtotal_fcfa;
  new.delivery_fee_fcfa := old.delivery_fee_fcfa;
  new.total_fcfa := old.total_fcfa;
  new.payment_method := old.payment_method;
  new.payment_status := old.payment_status;
  new.customer_phone := old.customer_phone;
  new.created_at := old.created_at;

  if new.order_status is not distinct from old.order_status then
    return new;
  end if;

  if new.order_status = 'cancelled' then
    if old.order_status = 'delivered' then
      raise exception 'delivered orders cannot be cancelled' using errcode = '22000';
    end if;
    return new;
  end if;

  if v_old_rank is null or v_new_rank is null or v_new_rank <> v_old_rank + 1 then
    raise exception 'invalid order status transition: % -> %', old.order_status, new.order_status
      using errcode = '22000';
  end if;

  return new;
end;
$$;

revoke all on function public.orders_enforce_flow() from public;

create or replace function public.lookup_guest_order(
  p_order_code text,
  p_phone text
)
returns jsonb
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_guest text := app_private.request_header('x-guest-id');
  v_ip text := split_part(
    coalesce(
      app_private.request_header('x-forwarded-for'),
      app_private.request_header('x-real-ip'),
      'unknown'
    ),
    ',',
    1
  );
  v_code text;
  v_phone text;
  v_failures integer;
  v_order public.orders;
  v_payload jsonb;
begin
  if v_guest is null or length(v_guest) < 8 then
    return null;
  end if;

  v_code := upper(btrim(coalesce(p_order_code, '')));
  v_code := regexp_replace(v_code, '^GD[[:space:]-]*', '');
  v_code := regexp_replace(v_code, '[^0-9A-F]', '', 'g');

  v_phone := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g');
  v_phone := right(v_phone, 9);

  if length(v_code) <> 6 or length(v_phone) <> 9 then
    return null;
  end if;

  delete from app_private.order_lookup_attempts
   where attempted_at < now() - interval '1 day';

  select count(*) into v_failures
    from app_private.order_lookup_attempts a
   where a.ip = v_ip
     and not a.succeeded
     and a.attempted_at > now() - interval '10 minutes';

  if v_failures >= 8 then
    return null;
  end if;

  select o.* into v_order
    from public.orders o
   where o.customer_id is null
     and o.customer_phone <> ''
     and right(regexp_replace(o.customer_phone, '[^0-9]', '', 'g'), 9) = v_phone
     and upper(substr(replace(o.id::text, '-', ''), 1, 6)) = v_code
   order by o.created_at desc
   limit 1;

  if not found then
    insert into app_private.order_lookup_attempts (ip, succeeded)
    values (v_ip, false);
    return null;
  end if;

  insert into app_private.order_lookup_attempts (ip, succeeded)
  values (v_ip, true);

  perform set_config('app.guest_recovery', 'on', true);
  update public.orders o
     set guest_id = v_guest
   where o.id = v_order.id;
  perform set_config('app.guest_recovery', 'off', true);

  select to_jsonb(o) into v_payload
    from public.orders o
   where o.id = v_order.id;

  return v_payload;
end;
$$;

revoke all on function public.lookup_guest_order(text, text) from public;
grant execute on function public.lookup_guest_order(text, text) to anon, authenticated;

comment on function public.lookup_guest_order(text, text) is
  'Rate-limited recovery by short order code plus customer phone; rebinds the order to the caller guest id.';
