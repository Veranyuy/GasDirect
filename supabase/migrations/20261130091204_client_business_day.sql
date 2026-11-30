-- The business date comes from the server, not the phone clock.
--
-- `confirmCashHandover()` posted `cashDayOf(DateTime.now())` as
-- `cash_handovers.business_date`. A device set to UTC (or any zone behind
-- Douala) between 23:00 and 00:00 UTC still says yesterday while the depot has
-- already opened a new business day, so the handover was filed against the day
-- before — the same off-by-an-hour boundary the server's day windows fixed.
--
-- The column now defaults to the Douala day, so the app sends no day at all and
-- the row is filed against the day the server received it. Asking the server
-- for its day first (an extra `rider_cash_day()` round trip) could itself
-- straddle local midnight, so nothing on the write path reads a clock.
--
-- `rider_cash_day()` returns the `business_date` it counted, so the card labels
-- the day it is showing. The stamp trigger refuses a `business_date` after
-- today in Douala, so an explicit date from a direct API caller still cannot
-- settle a day that has not started.

-- ---------------------------------------------------------------------------
-- The server owns the day
-- ---------------------------------------------------------------------------

alter table public.cash_handovers
  alter column business_date
  set default ((now() at time zone 'Africa/Douala')::date);

comment on column public.cash_handovers.business_date is
  'The delivery day the handover settles, in the depot''s local calendar (Africa/Douala); defaults to the day the server records it.';

-- ---------------------------------------------------------------------------
-- Only a day that has started can be settled
-- ---------------------------------------------------------------------------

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
  if new.business_date > (now() at time zone 'Africa/Douala')::date then
    raise exception 'a handover cannot be filed for a future business day'
      using errcode = '22000';
  end if;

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
-- The rider's card names the day it counted
-- ---------------------------------------------------------------------------
-- The return type gains a column, so the function is replaced rather than
-- `create or replace`d, and its grants are re-applied.

drop function if exists public.rider_cash_day();

create function public.rider_cash_day()
returns table (
  rider_id uuid,
  business_date date,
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
    (select day from local_day),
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
  'The signed-in approved rider''s cash due on the local business day (Douala), the handover for it, and the day itself so a client never guesses it from its own clock.';

notify pgrst, 'reload schema';
