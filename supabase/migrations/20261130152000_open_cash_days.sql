-- Earlier business days whose cash was never confirmed.
--
-- The depot's and the platform's cash reports read one day at a time, so a
-- rider who collected cash on a day nobody opened the report on is invisible:
-- the backlog only exists in the orders table, and the day picker cannot say
-- which days still owe cash.
--
-- `open_cash_days()` is that backlog. A day is open while at least one
-- delivered cash order has no handover for its rider (a handover is unique per
-- rider and day), and it reports the amount still to confirm, the orders behind
-- it and how many riders are involved.
--
-- Today is not listed: the day's cash is expected to be open until the riders
-- hand it over, and the report already opens on today. Cash with no rider is not
-- a rider's backlog either - nobody can confirm it, so it stays the report's
-- unassigned line.

create or replace function public.open_cash_days(
  p_distributor_id uuid default null,
  p_days integer default 14
)
returns table (
  business_date date,
  cash_due_fcfa integer,
  cash_orders integer,
  riders_pending integer
)
language plpgsql
stable
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_today date := (now() at time zone 'Africa/Douala')::date;
  -- The same span the day picker offers, clamped so one call cannot scan the
  -- whole order table.
  v_days integer := greatest(1, least(coalesce(p_days, 14), 366));
  v_depot uuid;
  v_first timestamptz;
  v_end timestamptz;
begin
  -- A depot reads its own backlog and nothing else; the platform reads any
  -- depot, or all of them when it names none.
  if app_private.is_active_admin() then
    v_depot := p_distributor_id;
  else
    v_depot := app_private.my_distributor_id();
    if v_depot is null
       or (p_distributor_id is not null and p_distributor_id <> v_depot) then
      raise exception 'only the depot or an admin can read open cash days'
        using errcode = '42501';
    end if;
  end if;

  -- Douala midnight to today's own midnight: yesterday and the days before it.
  v_first := (v_today - v_days)::timestamp at time zone 'Africa/Douala';
  v_end := v_today::timestamp at time zone 'Africa/Douala';

  return query
  with due as (
    select
      (coalesce(o.delivered_at, o.created_at) at time zone 'Africa/Douala')::date
        as day,
      o.rider_id,
      count(*)::integer as orders,
      sum(o.total_fcfa)::integer as amount
      from public.orders o
     where o.order_status = 'delivered'
       and o.payment_method in ('cash', 'cash_on_delivery')
       and o.rider_id is not null
       and coalesce(o.delivered_at, o.created_at) >= v_first
       and coalesce(o.delivered_at, o.created_at) < v_end
       and (v_depot is null or o.distributor_id = v_depot)
     group by 1, 2
  )
  select
    due.day,
    sum(due.amount)::integer,
    sum(due.orders)::integer,
    count(*)::integer
    from due
   where due.amount > 0
     and not exists (
       select 1
         from public.cash_handovers h
        where h.rider_id = due.rider_id
          and h.business_date = due.day
     )
   group by due.day
   order by due.day desc;
end;
$$;

revoke all on function public.open_cash_days(uuid, integer) from public, anon;
grant execute on function public.open_cash_days(uuid, integer) to authenticated;

comment on function public.open_cash_days(uuid, integer) is
  'Earlier business days (Douala) whose delivered cash-on-delivery orders have no confirmed handover, with the amount still to confirm; a depot sees its own, an admin any depot or all of them.';

notify pgrst, 'reload schema';
