-- A depot dispatches its own orders.
--
-- `orders_guard_rider_writes` came from rider mode: it pins `rider_id` and
-- `is_tracked` for every caller that is not the platform admin or an ops
-- dispatch session, so a rider cannot hand their delivery to someone else.
--
-- The marketplace gave that job to the distributor as well, and the guard
-- silently reverted it: the portal's rider assignment ran as the depot owner
-- (a normal signed-in account), returned 200, and the order kept
-- `rider_id = null`. Customers never saw a rider card and the depot's dispatch
-- tab looked empty however often it was retried.
--
-- The depot that owns the order is a dispatcher of its own fleet, so it joins
-- the exemption. RLS still decides whether it may update at all: the policy
-- requires `app_private.my_distributor_id() = distributor_id`, which is the
-- owner's *approved* depot, so a pending, rejected or suspended depot stays
-- read-only. `orders_guard_rider_depot` still refuses a rider from another
-- depot.

create or replace function public.orders_guard_rider_writes()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $function$
begin
  if app_private.is_active_admin()
     or app_private.is_dispatch()
     or app_private.owns_distributor(old.distributor_id) then
    return new;
  end if;

  new.rider_id := old.rider_id;
  new.is_tracked := old.is_tracked;
  return new;
end;
$function$;

revoke all on function public.orders_guard_rider_writes()
  from public, anon, authenticated;

notify pgrst, 'reload schema';
