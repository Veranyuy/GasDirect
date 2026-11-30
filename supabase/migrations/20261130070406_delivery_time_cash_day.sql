-- Cash is settled on the day it is collected.
--
-- The handover trigger and `rider_cash_day()` bucketed delivered cash orders by
-- `orders.created_at`, the day the customer placed the order. An order placed at
-- 23:50 and delivered at 00:10 was counted on the day the depot had already
-- settled: that day's variance stayed wrong, and the next day's handover never
-- saw the cash the rider was actually carrying.
--
-- `orders.delivered_at` fixes the day boundary. It is written by the trigger
-- below on the one write that closes the delivery, never accepted from a
-- client, and every cash read now uses it with `created_at` only as a fallback
-- for rows that predate the column.

alter table public.orders add column if not exists delivered_at timestamptz;

comment on column public.orders.delivered_at is
  'When the delivery was closed. Cash due is bucketed on this day, not created_at.';

-- Rows already delivered had no timestamp of their own. They keep the day they
-- were counted on until now, so no depot's settled history moves underneath it.
update public.orders
   set delivered_at = created_at
 where order_status = 'delivered'
   and delivered_at is null;

create index if not exists orders_delivered_at_idx
  on public.orders (delivered_at)
  where order_status = 'delivered';

-- ---------------------------------------------------------------------------
-- Stamp the delivery time
-- ---------------------------------------------------------------------------
-- A client may only move `order_status`, so it may not claim when the delivery
-- happened. Later edits to a delivered row (a rider reassignment, a note) keep
-- the timestamp the delivery was actually recorded at.

create or replace function public.orders_stamp_delivered_at()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
begin
  if new.order_status = 'delivered'
     and (tg_op = 'INSERT' or old.order_status is distinct from 'delivered') then
    new.delivered_at := now();
  elsif tg_op = 'UPDATE' then
    new.delivered_at := old.delivered_at;
  end if;

  return new;
end;
$$;

revoke all on function public.orders_stamp_delivered_at()
  from public, anon, authenticated;

drop trigger if exists orders_stamp_delivered_at on public.orders;
create trigger orders_stamp_delivered_at
  before insert or update on public.orders
  for each row execute function public.orders_stamp_delivered_at();

-- ---------------------------------------------------------------------------
-- Handover variance uses the delivery day
-- ---------------------------------------------------------------------------
-- Same trigger as before; only the day window changes. `coalesce` keeps any
-- delivered row that still has no `delivered_at` (a direct data fix, an import)
-- attributable instead of dropping it out of every day.

create or replace function public.cash_handovers_stamp()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_due integer;
  v_count integer;
begin
  select r.distributor_id
    into new.distributor_id
    from public.riders r
   where r.id = new.rider_id;

  select coalesce(sum(o.total_fcfa), 0)::integer, count(*)::integer
    into v_due, v_count
    from public.orders o
   where o.rider_id = new.rider_id
     and o.order_status = 'delivered'
     and o.payment_method in ('cash', 'cash_on_delivery')
     and coalesce(o.delivered_at, o.created_at)
           >= (new.business_date::timestamp at time zone 'Africa/Douala')
     and coalesce(o.delivered_at, o.created_at)
           < ((new.business_date + 1)::timestamp at time zone 'Africa/Douala');

  new.order_count := v_count;
  new.variance_fcfa := new.amount_fcfa - v_due;
  new.confirmed_at := now();
  new.confirmed_by := auth.uid();
  return new;
end;
$$;

revoke all on function public.cash_handovers_stamp()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Rider's own day uses the delivery day
-- ---------------------------------------------------------------------------

create or replace function public.rider_cash_day()
returns table (
  rider_id uuid,
  cash_due_fcfa integer,
  cash_orders integer,
  handed_over_fcfa integer,
  variance_fcfa integer,
  confirmed_at timestamptz
)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  with local_day as (
    -- The depot's calendar day (Cameroon, UTC+1), not the session timezone.
    select (now() at time zone 'Africa/Douala')::date as day
  ),
  rider as (
    select r.id
      from public.riders r
     where r.user_id = auth.uid()
       and r.approval_status = 'approved'
     limit 1
  ),
  due as (
    select
      coalesce(sum(o.total_fcfa), 0)::integer as amount,
      count(*)::integer as orders
      from public.orders o
      join rider on rider.id = o.rider_id
      cross join local_day
     where o.order_status = 'delivered'
       and o.payment_method in ('cash', 'cash_on_delivery')
       and coalesce(o.delivered_at, o.created_at)
             >= (local_day.day::timestamp at time zone 'Africa/Douala')
       and coalesce(o.delivered_at, o.created_at)
             < ((local_day.day + 1)::timestamp at time zone 'Africa/Douala')
  ),
  handover as (
    select h.amount_fcfa, h.variance_fcfa, h.confirmed_at
      from public.cash_handovers h
      join rider on rider.id = h.rider_id
      cross join local_day
     where h.business_date = local_day.day
     order by h.confirmed_at desc
     limit 1
  )
  select
    (select id from rider),
    due.amount,
    due.orders,
    handover.amount_fcfa,
    handover.variance_fcfa,
    handover.confirmed_at
  from due
  left join handover on true;
$$;

revoke all on function public.rider_cash_day() from public, anon;
grant execute on function public.rider_cash_day() to authenticated;

comment on function public.rider_cash_day() is
  'The signed-in approved rider''s cash due today, bucketed on delivery time, and the handover they confirmed for it.';

notify pgrst, 'reload schema';
