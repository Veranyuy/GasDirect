-- Daily cash reconciliation.
--
-- A rider collects cash on delivery; at the end of the day they hand it to the
-- depot and confirm the amount. Everything a depot or admin needs to see the
-- variance is derived from rows that already exist:
--
--   * cash due     delivered cash-on-delivery orders assigned to the rider,
--                  for the business date (orders.total_fcfa)
--   * handed over  cash_handovers.amount_fcfa, one row per rider per day
--   * variance     amount_fcfa - due, stamped server-side at confirmation
--
-- The variance is stored rather than recomputed, so an order corrected the next
-- day cannot silently rewrite what the rider and the depot agreed on. The table
-- is insert-only: a handover is an audit record, not an editable draft.

create table if not exists public.cash_handovers (
  id uuid primary key default gen_random_uuid(),
  rider_id uuid not null references public.riders(id) on delete cascade,
  distributor_id uuid references public.distributors(id) on delete set null,
  business_date date not null,
  amount_fcfa integer not null check (amount_fcfa >= 0),
  order_count integer not null default 0 check (order_count >= 0),
  variance_fcfa integer not null default 0,
  note text,
  confirmed_by uuid references auth.users(id) on delete set null,
  confirmed_at timestamptz not null default now(),
  unique (rider_id, business_date)
);

create index if not exists cash_handovers_depot_day_idx
  on public.cash_handovers (distributor_id, business_date);

comment on table public.cash_handovers is
  'One end-of-day cash handover per rider. Insert-only: the variance is stamped when it is confirmed.';
comment on column public.cash_handovers.business_date is
  'The delivery day the handover settles, in the depot''s local calendar (Africa/Douala).';
comment on column public.cash_handovers.variance_fcfa is
  'amount_fcfa minus the day''s delivered cash orders: negative is short, positive is over.';

-- ---------------------------------------------------------------------------
-- Stamp the handover from trusted rows
-- ---------------------------------------------------------------------------
-- The rider's client sends only the rider, the day and the amount. The depot,
-- the order count and the variance are read here so none of them can be
-- claimed by the caller. `confirmed_by` records which account signed it off.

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
     and o.created_at >= (new.business_date::timestamp at time zone 'Africa/Douala')
     and o.created_at < ((new.business_date + 1)::timestamp at time zone 'Africa/Douala');

  new.order_count := v_count;
  new.variance_fcfa := new.amount_fcfa - v_due;
  new.confirmed_at := now();
  new.confirmed_by := auth.uid();
  return new;
end;
$$;

revoke all on function public.cash_handovers_stamp()
  from public, anon, authenticated;

drop trigger if exists cash_handovers_stamp on public.cash_handovers;
create trigger cash_handovers_stamp
  before insert on public.cash_handovers
  for each row execute function public.cash_handovers_stamp();

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------

alter table public.cash_handovers enable row level security;

drop policy if exists "rider reads own handovers" on public.cash_handovers;
create policy "rider reads own handovers" on public.cash_handovers
  for select to authenticated
  using (
    exists (
      select 1
        from public.riders r
       where r.id = cash_handovers.rider_id
         and r.user_id = auth.uid()
    )
  );

drop policy if exists "rider confirms own handover" on public.cash_handovers;
create policy "rider confirms own handover" on public.cash_handovers
  for insert to authenticated
  with check (
    exists (
      select 1
        from public.riders r
       where r.id = cash_handovers.rider_id
         and r.user_id = auth.uid()
         and r.approval_status = 'approved'
    )
  );

drop policy if exists "depot reads own handovers" on public.cash_handovers;
create policy "depot reads own handovers" on public.cash_handovers
  for select to authenticated
  using (distributor_id = app_private.my_distributor_id());

drop policy if exists "admins read handovers" on public.cash_handovers;
create policy "admins read handovers" on public.cash_handovers
  for select to authenticated
  using (app_private.is_active_admin());

-- No update or delete policies: the row is the signed receipt. A rider who
-- mistyped contacts the depot, which can see the variance.

-- ---------------------------------------------------------------------------
-- Rider's own day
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
       and o.created_at >= (local_day.day::timestamp at time zone 'Africa/Douala')
       and o.created_at < ((local_day.day + 1)::timestamp at time zone 'Africa/Douala')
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
  'The signed-in approved rider''s cash due today, and the handover they confirmed for it.';

notify pgrst, 'reload schema';
