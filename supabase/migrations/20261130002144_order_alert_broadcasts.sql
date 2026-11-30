-- ---------------------------------------------------------------------------
-- Depot and rider inboxes: in-app order alerts on the topics they already use
-- ---------------------------------------------------------------------------
-- `orders_broadcast` fans a change out to `order:<id>` (the customer's tracking
-- screen) and `dispatch` (ops). Depots and riders had nothing, so their screens
-- only refreshed when opened or pulled by hand. Two more topics carry the same
-- safe fields — no customer phone numbers — so an open portal or rider
-- workspace can alert and reload:
--
--   depot:<distributor_id>   event `depot_order`
--   rider-orders:<rider_id>  event `rider_order`
--
-- A depot is alerted about a new order, a cancellation and a completed
-- delivery; a rider about a new assignment and a cancellation. Every other
-- status change still arrives on the same topic, so an open list can refresh,
-- but the app raises a snackbar only for the events that need attention.

create or replace function public.orders_broadcast()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_rider jsonb;
  v_is_new boolean := tg_op = 'INSERT';
  v_assigned boolean := false;
begin
  -- OLD is not assigned on INSERT, so only read it on UPDATE.
  if tg_op = 'UPDATE' then
    v_assigned := new.rider_id is distinct from old.rider_id;
  elsif tg_op = 'INSERT' then
    v_assigned := new.rider_id is not null;
  end if;

  if tg_op = 'UPDATE'
     and new.order_status is not distinct from old.order_status
     and new.rider_id is not distinct from old.rider_id
     and new.payment_status is not distinct from old.payment_status
     and new.is_tracked is not distinct from old.is_tracked then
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
      'is_tracked', new.is_tracked,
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

  perform realtime.send(
    jsonb_build_object(
      'order_id', new.id,
      'status', new.order_status,
      'is_new', v_is_new,
      'rider_assigned', v_assigned,
      'neighborhood', new.neighborhood,
      'city', new.city,
      'total_fcfa', new.total_fcfa
    ),
    'depot_order',
    'depot:' || new.distributor_id::text,
    false
  );

  if new.rider_id is not null then
    perform realtime.send(
      jsonb_build_object(
        'order_id', new.id,
        'status', new.order_status,
        'rider_assigned', v_assigned,
        'neighborhood', new.neighborhood,
        'city', new.city,
        'total_fcfa', new.total_fcfa
      ),
      'rider_order',
      'rider-orders:' || new.rider_id::text,
      false
    );
  end if;

  return new;
end;
$$;

revoke all on function public.orders_broadcast() from public, anon, authenticated;

notify pgrst, 'reload schema';
