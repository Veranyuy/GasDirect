-- The cash rules behind a handover, as pgTAP.
--
-- Covers the handover stamp trigger (due, variance, order count, no future
-- day), the today-only insert policy, and adjust_cash_handover():
--
--   * a rider cannot sign a correction on their own receipt;
--   * another depot cannot correct this depot's receipt;
--   * the depot can, twice, and both rows stay on the trail with its name;
--   * the handover row itself is never rewritten;
--   * a no-op, a short reason and an unknown id are refused;
--   * the rider's card and the depot's read see every correction, and another
--     depot sees none.
--
-- Run it with the local stack, which the script builds from the baseline and
-- these migrations:
--
--   supabase/tests/run-db-tests.sh
--
-- The file opens its own transaction and rolls it back, so the fixture users,
-- depots, rider, order and receipt leave nothing behind.

begin;

-- pgTAP ships in the extensions schema on Supabase. Every call is qualified so
-- it still resolves after the test switches to an authenticated role.
create extension if not exists pgtap with schema extensions;

-- The refusal assertions run while the caller is `authenticated`, so that role
-- needs to reach the schema the pgTAP functions live in.
grant usage on schema extensions to authenticated;

select extensions.plan(28);

-- ---------------------------------------------------------------------------
-- Fixture: two depots, a rider, and one delivered cash order for today
-- ---------------------------------------------------------------------------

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
-- against. Both timestamps sit on today's Douala day rather than "an hour
-- ago": a run just after local midnight would otherwise place the delivery on
-- yesterday and the stamp would measure a due of zero. The trigger that stamps
-- `delivered_at` is off for the fixture insert.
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
  (((now() at time zone 'Africa/Douala')::date)::timestamp
     at time zone 'Africa/Douala') + interval '30 minutes',
  (((now() at time zone 'Africa/Douala')::date)::timestamp
     at time zone 'Africa/Douala') + interval '1 hour'
);

alter table public.orders enable trigger orders_stamp_delivered_at;

-- ---------------------------------------------------------------------------
-- The rider files a receipt for today
-- ---------------------------------------------------------------------------
-- The id is fixed so the corrections below can name it without a lookup.

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000103',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

insert into public.cash_handovers (id, rider_id, amount_fcfa, note)
values (
  '7b1d0000-0000-4000-8000-000000000151',
  '7b1d0000-0000-4000-8000-000000000131',
  8000, 'typed at the depot'
);

reset role;

-- The stamp trigger measured the receipt against the day's delivered cash.
select extensions.is(
  (select due_fcfa
     from public.cash_handovers
    where id = '7b1d0000-0000-4000-8000-000000000151'),
  (select total_fcfa
     from public.orders
    where id = '7b1d0000-0000-4000-8000-000000000141'),
  'the handover is stamped with the day''s cash due'
);

select extensions.is(
  (select variance_fcfa
     from public.cash_handovers
    where id = '7b1d0000-0000-4000-8000-000000000151'),
  (select 8000 - total_fcfa
     from public.orders
    where id = '7b1d0000-0000-4000-8000-000000000141'),
  'the stamped variance is the filed amount minus that due'
);

select extensions.is(
  (select order_count
     from public.cash_handovers
    where id = '7b1d0000-0000-4000-8000-000000000151'),
  1,
  'the stamp records the cash orders behind the due'
);

-- A handover cannot be pre-filed for a day that has not happened.
select extensions.throws_ok(
  $$insert into public.cash_handovers (rider_id, business_date, amount_fcfa)
    values ('7b1d0000-0000-4000-8000-000000000131',
            (now() at time zone 'Africa/Douala')::date + 1, 1000)$$,
  '22000',
  'a handover cannot be filed for a future business day',
  'a future business day is refused by the stamp trigger'
);

-- ---------------------------------------------------------------------------
-- Nobody but the owning depot (or an admin) may correct the receipt
-- ---------------------------------------------------------------------------

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000103',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

select extensions.throws_ok(
  $$select public.adjust_cash_handover(
      '7b1d0000-0000-4000-8000-000000000151', 8300, 'rider tried to fix it')$$,
  '42501',
  'only the depot or an admin can correct a handover',
  'a rider cannot correct their own receipt'
);

-- The insert policy settles only the current day, so a hand-staged REST call
-- cannot pre-empt a past day's handover slot. Only the SQLSTATE is captured:
-- the message on an RLS refusal belongs to PostgreSQL, so the test does not
-- pin its wording.
do $$
begin
  insert into public.cash_handovers (rider_id, business_date, amount_fcfa)
  values ('7b1d0000-0000-4000-8000-000000000131',
          (now() at time zone 'Africa/Douala')::date - 1, 1000);
  perform set_config('gaztest.past_day', 'inserted', true);
exception
  when others then
    perform set_config('gaztest.past_day', sqlstate, true);
end;
$$;

reset role;

select extensions.is(
  current_setting('gaztest.past_day'),
  '42501',
  'a rider cannot file a handover for an earlier day over REST'
);

-- The other depot owns neither the rider nor the receipt; the function reads the
-- row as its definer and still has to refuse.
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000102',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

select extensions.throws_ok(
  $$select public.adjust_cash_handover(
      '7b1d0000-0000-4000-8000-000000000151', 8300, 'not my receipt')$$,
  '42501',
  'only the depot or an admin can correct a handover',
  'another depot cannot correct this depot''s receipt'
);

reset role;

-- ---------------------------------------------------------------------------
-- The owning depot corrects the amount twice
-- ---------------------------------------------------------------------------

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000101',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

-- The depot types the amount the receipt should hold; the function records the
-- difference against what it holds now.
create temporary table t_first as
  select * from public.adjust_cash_handover(
    '7b1d0000-0000-4000-8000-000000000151', 8300, 'mis-typed at the depot');

-- The second correction is measured against the corrected amount, not the filed
-- one, and both rows stay on the trail.
create temporary table t_second as
  select * from public.adjust_cash_handover(
    '7b1d0000-0000-4000-8000-000000000151', 8000, 'rider brought the change');

reset role;

select extensions.is(
  (select filed_fcfa from t_first),
  8000,
  'the receipt is still read as filed'
);

select extensions.is(
  (select adjusted_fcfa from t_first),
  300,
  'the correction is the difference the depot signed'
);

select extensions.is(
  (select amount_fcfa from t_first),
  8300,
  'the corrected receipt reads the amount the depot typed'
);

select extensions.is(
  (select due_fcfa from t_first),
  (select due_fcfa
     from public.cash_handovers
    where id = '7b1d0000-0000-4000-8000-000000000151'),
  'a correction never moves the stamped due'
);

select extensions.ok(
  (select amount_fcfa - due_fcfa = variance_fcfa from t_first),
  'the corrected variance is the amount minus the due'
);

select extensions.is(
  (select jsonb_array_length(adjustments) from t_first),
  1,
  'the first correction leaves one row on the trail'
);

select extensions.is(
  (select adjusted_fcfa from t_second),
  0,
  'two corrections can cancel out'
);

select extensions.is(
  (select amount_fcfa from t_second),
  8000,
  'the trail reads back to the filed amount'
);

select extensions.is(
  (select variance_fcfa from t_second),
  (select variance_fcfa
     from public.cash_handovers
    where id = '7b1d0000-0000-4000-8000-000000000151'),
  'the variance is back to the one stamped when the rider confirmed'
);

select extensions.is(
  (select count(*)::integer
     from public.cash_handover_adjustments
    where handover_id = '7b1d0000-0000-4000-8000-000000000151'),
  2,
  'both corrections stay on the trail'
);

select extensions.is(
  (select count(*)::integer
     from public.cash_handover_adjustments
    where handover_id = '7b1d0000-0000-4000-8000-000000000151'
      and adjusted_by_name = 'Adjustment Depot'),
  2,
  'every trail row names the depot that signed it'
);

select extensions.is(
  (select amount_fcfa
     from public.cash_handovers
    where id = '7b1d0000-0000-4000-8000-000000000151'),
  8000,
  'the handover row itself is never rewritten'
);

-- Nothing to correct, a reason too short, and an unknown id are all refused.
set local role authenticated;

select extensions.throws_ok(
  $$select public.adjust_cash_handover(
      '7b1d0000-0000-4000-8000-000000000151', 8000, 'same amount')$$,
  '22023',
  'the receipt already holds that amount',
  'a correction that changes nothing is refused'
);

select extensions.throws_ok(
  $$select public.adjust_cash_handover(
      '7b1d0000-0000-4000-8000-000000000151', 8100, 'why')$$,
  '22023',
  'a correction needs a reason of at least 4 characters',
  'a reason under four characters is refused'
);

select extensions.throws_ok(
  $$select public.adjust_cash_handover(
      '7b1d0000-0000-4000-8000-000000000199', 8100, 'no such receipt')$$,
  'P0002',
  'no handover with that id',
  'an unknown handover is refused'
);

reset role;

-- ---------------------------------------------------------------------------
-- What the rider and the depot read back
-- ---------------------------------------------------------------------------

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000103',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

create temporary table t_rider_day as
  select * from public.rider_cash_day();

-- Read through a setting while the rider is the role, so the assertion itself
-- runs as the test owner and only the number under test sees RLS.
select set_config(
  'gaztest.rider_trail',
  (select count(*)::text from public.cash_handover_adjustments),
  true
);

reset role;

select extensions.is(
  (select handed_over_fcfa from t_rider_day),
  8000,
  'the rider card still shows the amount they filed'
);

select extensions.is(
  (select jsonb_array_length(adjustments) from t_rider_day),
  2,
  'the rider card shows both corrections'
);

select extensions.is(
  (select (adjustments -> 0) ->> 'reason' from t_rider_day),
  'mis-typed at the depot',
  'the rider card keeps the first reason'
);

select extensions.is(
  current_setting('gaztest.rider_trail')::integer,
  2,
  'the rider reads the corrections on their own receipt'
);

-- The depot that owns the receipt sees both; another depot sees none.
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000101',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

select set_config(
  'gaztest.depot_trail',
  (select count(*)::text from public.cash_handover_adjustments),
  true
);

reset role;

select extensions.is(
  current_setting('gaztest.depot_trail')::integer,
  2,
  'the depot reads both corrections on its receipt'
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

select set_config(
  'gaztest.foreign_trail',
  (select count(*)::text from public.cash_handover_adjustments),
  true
);

reset role;

select extensions.is(
  current_setting('gaztest.foreign_trail')::integer,
  0,
  'another depot reads none of them'
);

select * from extensions.finish();

rollback;
