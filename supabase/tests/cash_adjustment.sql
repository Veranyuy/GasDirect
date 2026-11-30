-- A mis-typed handover is corrected, not rewritten.
--
-- The rider's receipt stays exactly as it was confirmed, and the depot signs a
-- correction beside it: how much it changed the receipt by, why, and who did
-- it. This checks the whole path on a migrated database:
--
--   * the rider cannot sign a correction;
--   * another depot cannot correct this depot's receipt;
--   * the depot can, twice, and both rows stay on the trail;
--   * the handover row itself is never touched;
--   * a no-op and a missing reason are refused;
--   * the rider's own card and the depot's read see the corrections.
--
-- Run against a migrated database:
--   psql "$SUPABASE_DB_URL" -f supabase/tests/cash_adjustment.sql
-- Everything rolls back.

begin;

-- Two depots, each with an owner account, so "another depot" is a real row.
insert into auth.users (id, email)
values
  ('7b1d0000-0000-4000-8000-000000000101', 'adjust-depot-a@example.test'),
  ('7b1d0000-0000-4000-8000-000000000102', 'adjust-depot-b@example.test'),
  ('7b1d0000-0000-4000-8000-000000000103', 'adjust-rider@example.test');

insert into public.distributors (
  id, owner_user_id, business_name, city, neighborhood, depot_address,
  phone, approval_status, is_open, commission_rate
) values (
  '7b1d0000-0000-4000-8000-000000000111',
  '7b1d0000-0000-4000-8000-000000000101',
  'Adjustment Depot', 'Buea', 'Test Adjustment',
  'Test Adjustment, behind the test depot', '600000101',
  'approved', true, 0.05
), (
  '7b1d0000-0000-4000-8000-000000000112',
  '7b1d0000-0000-4000-8000-000000000102',
  'Other Adjustment Depot', 'Buea', 'Test Adjustment',
  'Test Adjustment, nearby', '600000102',
  'approved', true, 0.05
);

insert into public.gas_products (
  id, distributor_id, brand, weight_kg, refill_price_fcfa, accent_hex,
  is_available, sort_order
) values (
  '7b1d0000-0000-4000-8000-000000000121',
  '7b1d0000-0000-4000-8000-000000000111',
  'Adjustment Gas', 12.5, 7900, '#1C6DD0', true, 900
);

insert into public.delivery_zones (
  id, distributor_id, city, neighborhood, delivery_fee_fcfa
) values (
  '7b1d0000-0000-4000-8000-000000000122',
  '7b1d0000-0000-4000-8000-000000000111',
  'Buea', 'Test Adjustment', 1000
);

insert into public.riders (
  id, user_id, distributor_id, full_name, phone, bike_plate, plate_number,
  city, approval_status, uses_app, is_online
) values (
  '7b1d0000-0000-4000-8000-000000000131',
  '7b1d0000-0000-4000-8000-000000000103',
  '7b1d0000-0000-4000-8000-000000000111',
  'Adjustment Rider', '600000103', 'SW 103 ZZ', 'SW 103 ZZ', 'Buea',
  'approved', true, true
);

-- One delivered cash order today, so the handover has a due to be measured
-- against.
alter table public.orders disable trigger orders_stamp_delivered_at;

insert into public.orders (
  id, guest_id, rider_id, product_id, quantity, city, neighborhood,
  landmark_note, delivery_lat, delivery_lng, customer_phone,
  payment_method, order_status, created_at, delivered_at
) values (
  '7b1d0000-0000-4000-8000-000000000141', 'adjust-guest',
  '7b1d0000-0000-4000-8000-000000000131',
  '7b1d0000-0000-4000-8000-000000000121', 1, 'Buea', 'Test Adjustment',
  'adjustment fixture', 4.148, 9.293, '671234567',
  'cash_on_delivery', 'delivered',
  now() - interval '2 hours', now() - interval '1 hour'
);

alter table public.orders enable trigger orders_stamp_delivered_at;

-- The rider files 8000 against a due of whatever the order totals.
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000103',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

insert into public.cash_handovers (rider_id, amount_fcfa, note)
values ('7b1d0000-0000-4000-8000-000000000131', 8000, 'typed at the depot');

-- The rider can see their receipt but cannot sign a correction for it.
do $$
declare
  v_handover uuid;
begin
  select id into v_handover
    from public.cash_handovers
   where rider_id = '7b1d0000-0000-4000-8000-000000000131';

  begin
    perform public.adjust_cash_handover(v_handover, 8300, 'rider tried to fix it');
    raise exception 'a rider was allowed to correct their own receipt';
  exception
    when insufficient_privilege then
      null;
  end;
end;
$$;

reset role;

-- The other depot cannot even see this receipt, so its id is passed the way a
-- hand-staged request would carry it: the function still has to refuse.
select set_config(
  'gaztest.handover',
  (select id::text
     from public.cash_handovers
    where rider_id = '7b1d0000-0000-4000-8000-000000000131'),
  true
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000102',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

-- The other depot owns neither the rider nor the receipt.
do $$
declare
  v_handover uuid := current_setting('gaztest.handover')::uuid;
begin
  begin
    perform public.adjust_cash_handover(v_handover, 8300, 'not my receipt');
    raise exception 'another depot corrected this receipt';
  exception
    when insufficient_privilege then
      null;
  end;
end;
$$;

reset role;

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000101',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

do $$
declare
  v_handover uuid;
  v_filed integer;
  v_due integer;
  v_stamped_variance integer;
  v_row record;
  v_trail integer;
begin
  select id, amount_fcfa, due_fcfa, variance_fcfa
    into v_handover, v_filed, v_due, v_stamped_variance
    from public.cash_handovers
   where rider_id = '7b1d0000-0000-4000-8000-000000000131';

  if v_filed <> 8000 then
    raise exception 'the handover was filed as %, expected 8000', v_filed;
  end if;

  -- The depot types the amount the receipt should hold.
  select * into v_row
    from public.adjust_cash_handover(v_handover, 8300, 'mis-typed at the depot');

  if v_row.filed_fcfa <> 8000 or v_row.adjusted_fcfa <> 300
     or v_row.amount_fcfa <> 8300 then
    raise exception
      'first correction read %/%/% , expected 8000/300/8300',
      v_row.filed_fcfa, v_row.adjusted_fcfa, v_row.amount_fcfa;
  end if;

  if v_row.due_fcfa <> v_due then
    raise exception 'the correction moved the stamped due % to %',
      v_due, v_row.due_fcfa;
  end if;

  if v_row.variance_fcfa <> 8300 - v_due then
    raise exception
      'corrected variance % does not equal 8300 minus the due %',
      v_row.variance_fcfa, v_due;
  end if;

  if jsonb_array_length(v_row.adjustments) <> 1 then
    raise exception 'the first correction left % trail rows, expected 1',
      jsonb_array_length(v_row.adjustments);
  end if;

  -- A second correction is measured against the corrected amount, not the
  -- filed one, and both rows stay on the trail.
  select * into v_row
    from public.adjust_cash_handover(v_handover, 8000, 'rider brought the change');

  if v_row.adjusted_fcfa <> 0 or v_row.amount_fcfa <> 8000
     or v_row.variance_fcfa <> v_stamped_variance then
    raise exception
      'the two corrections did not cancel: %/%/% vs stamped %',
      v_row.adjusted_fcfa, v_row.amount_fcfa, v_row.variance_fcfa,
      v_stamped_variance;
  end if;

  select count(*) into v_trail
    from public.cash_handover_adjustments
   where handover_id = v_handover;

  if v_trail <> 2 then
    raise exception 'the trail kept % rows, expected 2', v_trail;
  end if;

  -- Both rows name the depot that signed them, so the report shows who did it
  -- rather than an account id the app cannot resolve.
  if (
    select count(*)
      from public.cash_handover_adjustments
     where handover_id = v_handover
       and adjusted_by_name = 'Adjustment Depot'
  ) <> 2 then
    raise exception 'the trail does not name the depot that signed it';
  end if;

  -- The receipt itself is untouched.
  select amount_fcfa, variance_fcfa into v_filed, v_stamped_variance
    from public.cash_handovers
   where id = v_handover;

  if v_filed <> 8000 then
    raise exception 'the receipt amount was rewritten to %', v_filed;
  end if;

  -- Nothing to correct, and no reason, are both refused.
  begin
    perform public.adjust_cash_handover(v_handover, 8000, 'same amount');
    raise exception 'a no-op correction was recorded';
  exception
    when invalid_parameter_value then
      null;
  end;

  begin
    perform public.adjust_cash_handover(v_handover, 8100, 'why');
    raise exception 'a one-word reason was accepted';
  exception
    when invalid_parameter_value then
      null;
  end;

  begin
    perform public.adjust_cash_handover(
      '7b1d0000-0000-4000-8000-000000000199', 8100, 'no such receipt'
    );
    raise exception 'an unknown handover was corrected';
  exception
    when no_data_found then
      null;
  end;
end;
$$;

reset role;

-- The rider's own card reads the corrections, and the depot sees the same
-- trail: the receipt amount plus the deltas.
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000103',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

do $$
declare
  v_day record;
begin
  select * into v_day from public.rider_cash_day();

  if v_day.handed_over_fcfa <> 8000 then
    raise exception 'the rider card reads a filed amount of %',
      v_day.handed_over_fcfa;
  end if;

  if jsonb_array_length(v_day.adjustments) <> 2 then
    raise exception 'the rider card reads % corrections, expected 2',
      jsonb_array_length(v_day.adjustments);
  end if;

  if (v_day.adjustments -> 0 ->> 'reason') <> 'mis-typed at the depot' then
    raise exception 'the first correction reason was not kept: %',
      v_day.adjustments -> 0 ->> 'reason';
  end if;
end;
$$;

reset role;

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000101',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

do $$
declare
  v_trail integer;
begin
  select count(*) into v_trail
    from public.cash_handover_adjustments;

  if v_trail <> 2 then
    raise exception 'the depot reads % corrections, expected 2', v_trail;
  end if;
end;
$$;

reset role;

-- RLS keeps another depot's corrections out of reach.
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000102',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

do $$
declare
  v_foreign integer;
begin
  select count(*) into v_foreign
    from public.cash_handover_adjustments;

  if v_foreign <> 0 then
    raise exception 'another depot read % corrections', v_foreign;
  end if;
end;
$$;

reset role;

rollback;
