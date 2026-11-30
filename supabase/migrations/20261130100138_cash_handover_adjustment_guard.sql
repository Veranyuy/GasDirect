-- The guard compared the receipt's depot with the caller's depot directly.
-- For a rider both are null, so the comparison is null, `not null` is null, and
-- the IF body never ran: a rider could correct their own receipt.
-- `coalesce(..., false)` makes "owns no depot and is not an admin" a refusal.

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
  if not coalesce(
    app_private.is_active_admin()
    or v_handover.distributor_id = app_private.my_distributor_id(),
    false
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
