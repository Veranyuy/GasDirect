-- ---------------------------------------------------------------------------
-- The rider card shows the live average, not the seeded rating
-- ---------------------------------------------------------------------------
-- `guest_order_rider()` keeps returning the same safe subset (name, plate, GPS
-- and, for a phone-call delivery, the number), but the score now comes from
-- `rider_ratings`. A rider nobody has rated yet reports 0 reviews and a null
-- score, so the customer card shows no stars instead of a hard-coded 4.9.

drop function if exists public.guest_order_rider(uuid);

create function public.guest_order_rider(p_order_id uuid)
returns table (
  rider_name text,
  bike_plate text,
  rating numeric,
  latitude double precision,
  longitude double precision,
  is_online boolean,
  phone text,
  review_count integer
)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  select
    r.full_name,
    r.bike_plate,
    rr.rating,
    r.current_lat,
    r.current_lng,
    r.is_online,
    -- A phone-call-only delivery only works if the customer can call back.
    -- Tracked deliveries keep the number private as before.
    case when o.is_tracked then null else r.phone end,
    coalesce(rr.review_count, 0)
  from public.orders o
  join public.riders r on r.id = o.rider_id
  left join public.rider_ratings rr on rr.rider_id = r.id
  where o.id = p_order_id
    and (
      app_private.is_dispatch()
      or (
        o.guest_id is not null
        and o.guest_id = app_private.request_header('x-guest-id')
        and o.order_status not in ('delivered', 'cancelled')
      )
    )
  limit 1;
$$;

revoke all on function public.guest_order_rider(uuid) from public;
grant execute on function public.guest_order_rider(uuid) to anon, authenticated;

comment on function public.guest_order_rider(uuid) is
  'Safe rider card for the owner of an active order (x-guest-id) or a dispatch session, with the live review average; the phone number is returned only for a phone-call delivery.';

notify pgrst, 'reload schema';
