-- Rider privacy.
--
-- The old policy let any anonymous client select every rider row, including
-- phone numbers and live GPS. Only the dispatch session may read the table
-- now. Customers get the four safe fields for the rider assigned to their own
-- order through a SECURITY DEFINER RPC, and the public order broadcast no
-- longer carries the rider's phone number.

drop policy if exists "riders readable by everyone" on public.riders;
drop policy if exists "dispatch can read riders" on public.riders;

create policy "dispatch can read riders" on public.riders
  for select to anon, authenticated
  using (app_private.is_dispatch());

create or replace function public.guest_order_rider(p_order_id uuid)
returns table (
  rider_name text,
  bike_plate text,
  rating numeric,
  latitude double precision,
  longitude double precision,
  is_online boolean
)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select
    r.full_name,
    r.bike_plate,
    r.rating,
    r.current_lat,
    r.current_lng,
    r.is_online
  from public.orders o
  join public.riders r on r.id = o.rider_id
  where o.id = p_order_id
    and (
      app_private.is_dispatch()
      or (
        o.guest_id is not null
        and o.guest_id = app_private.request_header('x-guest-id')
      )
    )
  limit 1;
$$;

revoke all on function public.guest_order_rider(uuid) from public;
grant execute on function public.guest_order_rider(uuid) to anon, authenticated;

comment on function public.guest_order_rider(uuid) is
  'Safe rider card for the order owner (x-guest-id) or a dispatch session; never returns phone numbers.';

create or replace function public.orders_broadcast()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_rider jsonb;
begin
  if tg_op = 'UPDATE'
     and new.order_status is not distinct from old.order_status
     and new.rider_id is not distinct from old.rider_id
     and new.payment_status is not distinct from old.payment_status then
    return new;
  end if;

  if new.rider_id is not null then
    select jsonb_build_object(
      'id', r.id,
      'name', r.full_name,
      'bike_plate', r.bike_plate,
      'rating', r.rating,
      'latitude', r.current_lat,
      'longitude', r.current_lng,
      'is_online', r.is_online
    ) into v_rider
    from public.riders r
    where r.id = new.rider_id;
  end if;

  perform realtime.send(
    jsonb_build_object(
      'order_id', new.id,
      'status', new.order_status,
      'rider_id', new.rider_id,
      'rider', v_rider,
      'payment_status', new.payment_status,
      'payment_method', new.payment_method,
      'total_fcfa', new.total_fcfa,
      'changed_at', now()
    ),
    'order_changed',
    'order:' || new.id::text,
    false
  );

  if tg_op = 'INSERT' then
    perform realtime.send(
      jsonb_build_object(
        'order_id', new.id,
        'city', new.city,
        'neighborhood', new.neighborhood,
        'status', new.order_status,
        'payment_status', new.payment_status,
        'total_fcfa', new.total_fcfa,
        'created_at', new.created_at
      ),
      'dispatch_order',
      'dispatch',
      false
    );
  end if;

  return new;
end;
$$;

revoke all on function public.orders_broadcast() from public;
