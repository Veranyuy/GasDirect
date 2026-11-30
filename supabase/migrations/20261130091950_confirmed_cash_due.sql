-- The handover receipt records the due it was measured against.
--
-- `variance_fcfa` is stamped as `amount_fcfa - due` at confirmation, but the
-- due itself was never kept: `rider_cash_day()` and the depot/admin reports
-- recompute it from today's orders. Correcting an order afterwards therefore
-- left a card whose due, handed-over and variance no longer add up, with no way
-- to tell that the due moved rather than the rider being short.
--
-- `due_fcfa` is that number, written by the same trigger as the variance, so
-- `amount_fcfa - due_fcfa = variance_fcfa` always holds for a confirmed row. A
-- recomputed due can then be shown as a drift instead of silently changing what
-- the rider and the depot agreed on.

alter table public.cash_handovers
  add column if not exists due_fcfa integer not null default 0
    check (due_fcfa >= 0);

comment on column public.cash_handovers.due_fcfa is
  'Delivered cash the handover was measured against at confirmation; variance_fcfa is amount_fcfa minus this. A later order correction does not move it.';

-- Rows confirmed before the column existed still know the due from the
-- difference that was stamped with them.
update public.cash_handovers
   set due_fcfa = amount_fcfa - variance_fcfa
 where due_fcfa = 0;

-- ---------------------------------------------------------------------------
-- Stamp the due with the variance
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

  new.due_fcfa := v_due;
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
-- The rider's card reads the due its handover settled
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
  due_fcfa integer,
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
    select h.amount_fcfa, h.variance_fcfa, h.due_fcfa, h.confirmed_at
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
    handover.due_fcfa,
    handover.confirmed_at
  from due
  left join handover on true;
$$;

revoke all on function public.rider_cash_day() from public, anon;
grant execute on function public.rider_cash_day() to authenticated;

comment on function public.rider_cash_day() is
  'The signed-in approved rider''s cash due on the local business day (Douala), the handover for it with the due it settled, and the day itself so a client never guesses it from its own clock.';

notify pgrst, 'reload schema';
