-- Correcting a handover the depot filed with the wrong amount.
--
-- `cash_handovers` is insert-only: the row is the rider's signed receipt, and a
-- mistyped amount could not be fixed at all. Rewriting it would also destroy
-- the only record of what was actually confirmed.
--
-- A correction is therefore its own row: how much the depot added to or took
-- off the receipt, why, and who did it. The receipt keeps the amount the rider
-- confirmed, so the trail reads `filed`, then one or more signed deltas.
--
-- What the depot holds is `amount_fcfa` plus its deltas, and the variance moves
-- by the same amount, so `effective - due` still equals the difference between
-- the cash handed over and the cash owed.

create table if not exists public.cash_handover_adjustments (
  id uuid primary key default gen_random_uuid(),
  handover_id uuid not null
    references public.cash_handovers(id) on delete cascade,
  delta_fcfa integer not null check (delta_fcfa <> 0),
  reason text not null check (length(btrim(reason)) between 4 and 280),
  adjusted_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists cash_handover_adjustments_handover_idx
  on public.cash_handover_adjustments (handover_id);

comment on table public.cash_handover_adjustments is
  'Signed corrections to a confirmed handover. Insert-only: the handover row keeps the amount the rider confirmed, and the depot holds that amount plus these deltas.';
comment on column public.cash_handover_adjustments.delta_fcfa is
  'Added to cash_handovers.amount_fcfa: negative when the receipt was too high.';

-- ---------------------------------------------------------------------------
-- Who may read corrections
-- ---------------------------------------------------------------------------
-- Everyone who can already see the receipt sees its corrections: the rider
-- whose day it is, the depot, and the platform. There is no insert, update or
-- delete policy — a correction is only ever written by the function below.

alter table public.cash_handover_adjustments enable row level security;

drop policy if exists "rider reads own handover corrections"
  on public.cash_handover_adjustments;
create policy "rider reads own handover corrections"
  on public.cash_handover_adjustments
  for select to authenticated
  using (
    exists (
      select 1
        from public.cash_handovers h
        join public.riders r on r.id = h.rider_id
       where h.id = cash_handover_adjustments.handover_id
         and r.user_id = auth.uid()
    )
  );

drop policy if exists "depot reads own handover corrections"
  on public.cash_handover_adjustments;
create policy "depot reads own handover corrections"
  on public.cash_handover_adjustments
  for select to authenticated
  using (
    exists (
      select 1
        from public.cash_handovers h
       where h.id = cash_handover_adjustments.handover_id
         and h.distributor_id = app_private.my_distributor_id()
    )
  );

drop policy if exists "admins read handover corrections"
  on public.cash_handover_adjustments;
create policy "admins read handover corrections"
  on public.cash_handover_adjustments
  for select to authenticated
  using (app_private.is_active_admin());

-- ---------------------------------------------------------------------------
-- Correct an amount
-- ---------------------------------------------------------------------------
-- The caller names the amount the receipt should hold, not the difference:
-- the depot reads the row, types the right figure, and the difference against
-- every correction so far is recorded. Two depots correcting at once therefore
-- cannot each apply a stale delta — the row is locked while it is worked on.

create or replace function public.adjust_cash_handover(
  p_handover_id uuid,
  p_amount_fcfa integer,
  p_reason text
)
returns table (
  handover_id uuid,
  filed_fcfa integer,
  adjusted_fcfa integer,
  amount_fcfa integer,
  due_fcfa integer,
  variance_fcfa integer,
  adjustments jsonb
)
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_handover public.cash_handovers%rowtype;
  v_adjusted integer;
  v_delta integer;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if p_amount_fcfa is null or p_amount_fcfa < 0 then
    raise exception 'the corrected amount must be zero or more'
      using errcode = '22023';
  end if;

  if length(v_reason) < 4 then
    raise exception 'a correction needs a reason of at least 4 characters'
      using errcode = '22023';
  end if;

  select * into v_handover
    from public.cash_handovers h
   where h.id = p_handover_id
     for update;

  if not found then
    raise exception 'no handover with that id' using errcode = 'P0002';
  end if;

  -- The depot that owns the receipt, or the platform. A rider can read their
  -- own corrections but never sign one.
  if not (
    app_private.is_active_admin()
    or v_handover.distributor_id = app_private.my_distributor_id()
  ) then
    raise exception 'only the depot or an admin can correct a handover'
      using errcode = '42501';
  end if;

  select coalesce(sum(a.delta_fcfa), 0)::integer
    into v_adjusted
    from public.cash_handover_adjustments a
   where a.handover_id = v_handover.id;

  v_delta := p_amount_fcfa - (v_handover.amount_fcfa + v_adjusted);

  if v_delta = 0 then
    raise exception 'the receipt already holds that amount'
      using errcode = '22023';
  end if;

  insert into public.cash_handover_adjustments
    (handover_id, delta_fcfa, reason, adjusted_by)
  values
    (v_handover.id, v_delta, v_reason, auth.uid());

  return query
  select h.id,
         h.amount_fcfa,
         coalesce(sum(a.delta_fcfa), 0)::integer,
         h.amount_fcfa + coalesce(sum(a.delta_fcfa), 0)::integer,
         h.due_fcfa,
         h.amount_fcfa + coalesce(sum(a.delta_fcfa), 0)::integer - h.due_fcfa,
         coalesce(
           jsonb_agg(
             jsonb_build_object(
               'delta_fcfa', a.delta_fcfa,
               'reason', a.reason,
               'created_at', a.created_at
             )
             order by a.created_at
           ) filter (where a.id is not null),
           '[]'::jsonb
         )
    from public.cash_handovers h
    left join public.cash_handover_adjustments a on a.handover_id = h.id
   where h.id = v_handover.id
   group by h.id;
end;
$$;

revoke all on function public.adjust_cash_handover(uuid, integer, text)
  from public, anon;
grant execute on function public.adjust_cash_handover(uuid, integer, text)
  to authenticated;

comment on function public.adjust_cash_handover(uuid, integer, text) is
  'Records a signed correction to a confirmed handover and returns the receipt with every correction applied; the handover row itself is never changed.';

-- ---------------------------------------------------------------------------
-- The rider's card reads its receipt's corrections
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
  confirmed_at timestamptz,
  adjustments jsonb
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
    select h.id, h.amount_fcfa, h.variance_fcfa, h.due_fcfa, h.confirmed_at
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
    handover.confirmed_at,
    coalesce((
      select jsonb_agg(
               jsonb_build_object(
                 'delta_fcfa', a.delta_fcfa,
                 'reason', a.reason,
                 'created_at', a.created_at
               )
               order by a.created_at
             )
        from public.cash_handover_adjustments a
       where a.handover_id = handover.id
    ), '[]'::jsonb)
  from due
  left join handover on true;
$$;

revoke all on function public.rider_cash_day() from public, anon;
grant execute on function public.rider_cash_day() to authenticated;

comment on function public.rider_cash_day() is
  'The signed-in approved rider''s cash due on the local business day (Douala), the handover for it with the due it settled and any corrections the depot signed, and the day itself so a client never guesses it from its own clock.';

notify pgrst, 'reload schema';
