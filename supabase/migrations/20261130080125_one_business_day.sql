-- One business day for "today".
--
-- Two cards still took "today" from `date_trunc('day', now())`, midnight in the
-- session's timezone — UTC on Supabase. In Douala that is 01:00, so for the
-- first hour of every local day:
--
--   * `rider_day_summary()` counted the previous evening's deliveries while
--     `rider_cash_day()` had already moved to the new day, so the rider's two
--     cards disagreed by exactly the deliveries closed after local midnight;
--   * `distributor_earnings()` reported yesterday's orders, cash and commission.
--
-- Both now take the day from `Africa/Douala` — the same calendar `cash_handovers.business_date`
-- and every cash read already use — and count a delivery on `delivered_at`, the
-- moment the cash is collected, instead of `created_at`, the moment the customer
-- ordered. An order placed at 23:50 and delivered at 00:10 is the new day's work
-- on every card.
--
-- `distributor_earnings()` keeps one deliberate split: orders are counted on
-- the day they were received (`created_at`), while money and commission follow
-- the delivery (`delivered_at`, falling back to `created_at` only for rows that
-- predate the column). Its week columns use the same split from Monday in
-- Douala, so a Sunday-night order delivered on Monday is this week's cash even
-- though it was last week's order.

-- ---------------------------------------------------------------------------
-- Rider workspace: deliveries today on the same day as cash due today
-- ---------------------------------------------------------------------------

create or replace function public.rider_day_summary()
returns table (delivered_count integer, cash_collected_fcfa integer)
language sql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
  with local_day as (
    -- The depot's calendar day (Cameroon, UTC+1), not the session timezone.
    select (now() at time zone 'Africa/Douala')::date as day
  )
  select
    count(*)::integer,
    coalesce(sum(o.total_fcfa) filter (
      where o.payment_method in ('cash', 'cash_on_delivery')
    ), 0)::integer
  from public.orders o
  join public.riders r on r.id = o.rider_id
  cross join local_day
  where r.user_id = auth.uid()
    and r.approval_status = 'approved'
    and o.order_status = 'delivered'
    and coalesce(o.delivered_at, o.created_at)
          >= (local_day.day::timestamp at time zone 'Africa/Douala')
    and coalesce(o.delivered_at, o.created_at)
          < ((local_day.day + 1)::timestamp at time zone 'Africa/Douala');
$$;

revoke all on function public.rider_day_summary() from public;
grant execute on function public.rider_day_summary() to authenticated;

comment on function public.rider_day_summary() is
  'Deliveries closed on the local business day by the signed-in rider, and the cash collected on them; the same day and delivery time as rider_cash_day().';

-- ---------------------------------------------------------------------------
-- Depot portal: today's orders, cash and commission on that same day
-- ---------------------------------------------------------------------------

create or replace function public.distributor_earnings()
returns table (
  today_orders integer,
  today_cash_fcfa bigint,
  week_orders integer,
  week_cash_fcfa bigint,
  today_commission_fcfa bigint,
  week_commission_fcfa bigint,
  pending_orders integer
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
  bounds as (
    select
      (day::timestamp at time zone 'Africa/Douala') as day_start,
      ((day + 1)::timestamp at time zone 'Africa/Douala') as day_end,
      (date_trunc('week', day::timestamp) at time zone 'Africa/Douala')
        as week_start
    from local_day
  ),
  depot as (
    select d.id, d.commission_rate
    from public.distributors d
    where d.owner_user_id = auth.uid()
    limit 1
  ),
  orders as (
    select
      o.created_at,
      o.total_fcfa,
      o.order_status,
      o.payment_method,
      -- The delivery closes the day the money moved; created_at is only the
      -- fallback for a delivered row that predates `delivered_at`.
      coalesce(o.delivered_at, o.created_at) as closed_at
    from public.orders o
    join depot d on d.id = o.distributor_id
  )
  select
    -- Orders received today; money is counted on the day it was collected.
    count(*) filter (
      where created_at >= day_start
        and created_at < day_end
        and order_status <> 'cancelled'
    )::integer,
    coalesce(sum(total_fcfa) filter (
      where closed_at >= day_start
        and closed_at < day_end
        and order_status = 'delivered'
        and payment_method in ('cash', 'cash_on_delivery')
    ), 0)::bigint,
    count(*) filter (
      where created_at >= week_start
        and order_status <> 'cancelled'
    )::integer,
    coalesce(sum(total_fcfa) filter (
      where closed_at >= week_start
        and order_status = 'delivered'
        and payment_method in ('cash', 'cash_on_delivery')
    ), 0)::bigint,
    coalesce(round(sum(total_fcfa) filter (
      where closed_at >= day_start
        and closed_at < day_end
        and order_status = 'delivered'
    ) * (select commission_rate from depot)), 0)::bigint,
    coalesce(round(sum(total_fcfa) filter (
      where closed_at >= week_start
        and order_status = 'delivered'
    ) * (select commission_rate from depot)), 0)::bigint,
    count(*) filter (
      where order_status not in ('delivered', 'cancelled')
    )::integer
  from orders
  cross join bounds;
$$;

revoke all on function public.distributor_earnings() from public, anon;
grant execute on function public.distributor_earnings() to authenticated;

comment on function public.distributor_earnings() is
  'Orders received, cash collected and commission for the signed-in distributor owner on the local business day (Africa/Douala): orders by received date, money and commission by delivery date, today and this week.';

notify pgrst, 'reload schema';
