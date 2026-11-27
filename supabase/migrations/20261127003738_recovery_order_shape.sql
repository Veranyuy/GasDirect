-- Recovery should return the same product snapshot the customer list uses,
-- otherwise a recovered refill renders as a generic "Gas (12.5 KG)" row.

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

  select to_jsonb(o) || jsonb_build_object('product', to_jsonb(p))
    into v_payload
    from public.orders o
    left join public.gas_products p on p.id = o.product_id
   where o.id = v_order.id;

  return v_payload;
end;
$$;

revoke all on function public.lookup_guest_order(text, text) from public;
grant execute on function public.lookup_guest_order(text, text) to anon, authenticated;
