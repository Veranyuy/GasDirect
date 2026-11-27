-- Rider cards are only for live deliveries.
--
-- `guest_order_rider` used to return the assigned rider for any order the guest
-- owned, so a finished delivery (or a cancelled order) kept exposing the
-- rider's live GPS, plate and rating to that device. The owner branch now
-- requires an active order. Dispatch access is unchanged: the `riders` policy
-- still lets a dispatch session read the table, and the RPC still returns the
-- rider card for any order when the caller is dispatch.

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
        and o.order_status not in ('delivered', 'cancelled')
      )
    )
  limit 1;
$$;

revoke all on function public.guest_order_rider(uuid) from public;
grant execute on function public.guest_order_rider(uuid) to anon, authenticated;

comment on function public.guest_order_rider(uuid) is
  'Safe rider card for the owner of an active order (x-guest-id) or a dispatch session; never returns phone numbers.';
