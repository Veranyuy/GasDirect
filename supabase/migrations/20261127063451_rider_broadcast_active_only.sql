-- Live rider GPS is only published while the rider is on a delivery.
--
-- `guest_order_rider` refuses the rider card for delivered or cancelled
-- orders, but `riders_broadcast` still fanned every position update out to the
-- `rider:<uuid>` topic, which any client holding the anon key can join. A
-- device that once learned the rider id (from a rider card or an
-- `order_changed` payload) could therefore keep tracking that rider after the
-- delivery closed.
--
-- The trigger now publishes only while the rider has an order that is not
-- delivered or cancelled - the same "active" definition `OrderStatus.isActive`
-- uses on the client. Dispatch reads positions straight from the table, so no
-- legitimate consumer depends on the idle broadcast.

create or replace function app_private.rider_has_active_order(p_rider_id uuid)
returns boolean
language sql
stable
set search_path = public, app_private, pg_catalog
as $$
  select exists (
    select 1
    from public.orders o
    where o.rider_id = p_rider_id
      and o.order_status not in ('delivered', 'cancelled')
  );
$$;

revoke all on function app_private.rider_has_active_order(uuid)
  from public, anon, authenticated;

comment on function app_private.rider_has_active_order(uuid) is
  'True while the rider is assigned to an order that is not delivered or cancelled.';

create or replace function public.riders_broadcast()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
begin
  if tg_op = 'UPDATE'
     and new.current_lat is not distinct from old.current_lat
     and new.current_lng is not distinct from old.current_lng
     and new.is_online is not distinct from old.is_online then
    return new;
  end if;

  if not app_private.rider_has_active_order(new.id) then
    return new;
  end if;

  -- A rider without a GPS fix yet is sent as null; the tracking screen already
  -- ignores a fix that carries no coordinates.
  perform realtime.send(
    jsonb_build_object(
      'rider_id', new.id,
      'latitude', new.current_lat,
      'longitude', new.current_lng,
      'is_online', new.is_online,
      'changed_at', now()
    ),
    'rider_location',
    'rider:' || new.id::text,
    false
  );

  return new;
end;
$$;

revoke all on function public.riders_broadcast()
  from public, anon, authenticated;
