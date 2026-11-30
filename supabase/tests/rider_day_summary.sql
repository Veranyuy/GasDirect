-- "Today" is one business day, and every card on it changes over together at
-- local midnight in Douala, on the delivery time. 00:10 local is still 23:10
-- the previous day in UTC, which is exactly where the rider's delivery card
-- and the depot's earnings used to fall an hour behind the cash card.
--
-- The same fixtures check both surfaces:
--   * rider_day_summary() and rider_cash_day(), the rider's two cards;
--   * distributor_earnings(), the depot's orders / cash / commission, whose
--     three "today" columns now read created_at and delivered_at on that day.
--
-- Run against a migrated database:
--   psql "$SUPABASE_DB_URL" -f supabase/tests/rider_day_summary.sql
-- Everything rolls back.

begin;

-- A depot owner and an isolated depot, with its own catalogue row and zone, so
-- no seeded order can land in the depot's figures while this runs.
insert into auth.users (id, email)
values (
  '7b1d0000-0000-4000-8000-000000000003',
  'depot-day-summary@example.test'
);

insert into public.distributors (
  id, owner_user_id, business_name, city, neighborhood, depot_address,
  phone, approval_status, is_open, commission_rate
) values (
  '7b1d0000-0000-4000-8000-000000000004',
  '7b1d0000-0000-4000-8000-000000000003',
  'Midnight Boundary Depot', 'Buea', 'Test Boundary',
  'Test Boundary, behind the test depot', '600000004',
  'approved', true, 0.05
);

insert into public.gas_products (
  id, distributor_id, brand, weight_kg, refill_price_fcfa, accent_hex,
  is_available, sort_order
) values (
  '7b1d0000-0000-4000-8000-000000000005',
  '7b1d0000-0000-4000-8000-000000000004',
  'Boundary Gas', 12.5, 7900, '#1C6DD0', true, 900
);

insert into public.delivery_zones (
  id, distributor_id, city, neighborhood, delivery_fee_fcfa
) values (
  '7b1d0000-0000-4000-8000-000000000006',
  '7b1d0000-0000-4000-8000-000000000004',
  'Buea', 'Test Boundary', 1000
);

-- A signed-in app rider of that depot. `riders.user_id` references
-- `auth.users`, so the account is created here (and rolled back) rather than
-- borrowed from seeded data.
insert into auth.users (id, email)
values (
  '7b1d0000-0000-4000-8000-000000000001',
  'rider-day-summary@example.test'
);

insert into public.riders (
  id, user_id, distributor_id, full_name, phone, bike_plate, plate_number,
  city, approval_status, uses_app, is_online
) values (
  '7b1d0000-0000-4000-8000-000000000002',
  '7b1d0000-0000-4000-8000-000000000001',
  '7b1d0000-0000-4000-8000-000000000004',
  'Midnight Boundary Rider', '600000003', 'SW 003 ZZ', 'SW 003 ZZ', 'Buea',
  'approved', true, true
);

do $$
declare
  v_rider uuid := '7b1d0000-0000-4000-8000-000000000002';
  v_today uuid := '7b1d0000-0000-4000-8000-000000000011';
  v_yesterday uuid := '7b1d0000-0000-4000-8000-000000000012';
  v_received uuid := '7b1d0000-0000-4000-8000-000000000013';
  v_product uuid := '7b1d0000-0000-4000-8000-000000000005';
  v_city text := 'Buea';
  v_hood text := 'Test Boundary';
  v_start timestamptz;
  v_total integer;
begin
  v_start := ((now() at time zone 'Africa/Douala')::date)::timestamp
             at time zone 'Africa/Douala';

  -- Both deliveries were placed the evening before, in the same UTC day as the
  -- 00:10 delivery: that is why "today" on the UTC clock used to miss it.

  alter table public.orders disable trigger orders_stamp_delivered_at;
  insert into public.orders (
    id, guest_id, rider_id, product_id, quantity, city, neighborhood,
    landmark_note, delivery_lat, delivery_lng, customer_phone,
    payment_method, order_status, created_at
  ) values (
    v_today, 'day-boundary-guest', v_rider, v_product, 1, v_city, v_hood,
    'delivered just after local midnight', 4.148, 9.293, '671234567',
    'cash_on_delivery', 'delivered', v_start - interval '10 minutes'
  ), (
    v_yesterday, 'day-boundary-guest', v_rider, v_product, 1, v_city, v_hood,
    'delivered just before local midnight', 4.148, 9.293, '671234567',
    'cash_on_delivery', 'delivered', v_start - interval '1 hour'
  );

  -- Both rows are closed now; move them to 00:10 today and 23:50 yesterday in
  -- Douala. The stamp trigger owns `delivered_at`, so it is switched off for
  -- the back-dating.

  update public.orders set delivered_at = v_start + interval '10 minutes'
   where id = v_today;
  update public.orders set delivered_at = v_start - interval '10 minutes'
   where id = v_yesterday;
  alter table public.orders enable trigger orders_stamp_delivered_at;

  -- Placed in the local day's first hour and still open: the depot must count
  -- it as an order received today even though UTC still says yesterday, and it
  -- must not add anything to today's cash or commission.
  insert into public.orders (
    id, guest_id, product_id, quantity, city, neighborhood, landmark_note,
    delivery_lat, delivery_lng, customer_phone, payment_method, order_status,
    created_at
  ) values (
    v_received, 'day-boundary-guest', v_product, 1, v_city, v_hood,
    'placed just after local midnight', 4.148, 9.293, '671234567',
    'cash_on_delivery', 'confirming', v_start + interval '20 minutes'
  );

  select total_fcfa into v_total from public.orders where id = v_today;
  perform set_config('gaztest.today_cash', v_total::text, true);
  perform set_config(
    'gaztest.depot_commission',
    (select commission_rate::text
       from public.distributors
      where id = '7b1d0000-0000-4000-8000-000000000004'),
    true
  );
end;
$$;

-- The rider's own session; both cards run as this account.
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000001',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

do $$
declare
  v_day date;
  v_deliveries integer;
  v_summary_cash integer;
  v_due integer;
  v_due_orders integer;
  v_expected integer := current_setting('gaztest.today_cash')::integer;
begin
  select delivered_count, cash_collected_fcfa
    into v_deliveries, v_summary_cash
    from public.rider_day_summary();

  -- Only the 00:10 delivery belongs to today; 23:50 belongs to yesterday even
  -- though it is in the same UTC day.
  if v_deliveries <> 1 then
    raise exception
      'delivery card counted % deliveries, expected only the 00:10 one',
      v_deliveries;
  end if;

  if v_summary_cash <> v_expected then
    raise exception
      'delivery card cash is %, expected %', v_summary_cash, v_expected;
  end if;

  select business_date, cash_due_fcfa, cash_orders
    into v_day, v_due, v_due_orders
    from public.rider_cash_day();

  -- The card ships its own business date, and the app posts the handover to
  -- this day instead of the phone's clock.
  if v_day <> (now() at time zone 'Africa/Douala')::date then
    raise exception
      'cash card business date is %, expected the Douala day %',
      v_day, (now() at time zone 'Africa/Douala')::date;
  end if;

  -- The two cards are the disagreement this migration fixes: same day, same
  -- delivery time, so the same delivery and the same cash.
  if v_due_orders <> v_deliveries or v_due <> v_summary_cash then
    raise exception
      'cards disagree: delivery card %/% vs cash card %/%',
      v_deliveries, v_summary_cash, v_due_orders, v_due;
  end if;
end;
$$;

-- A handover settles only the day in progress: tomorrow in Douala is refused
-- by the stamp trigger, and a past date by the rider's insert policy, so
-- neither a phone on the wrong day nor a hand-crafted REST call can file a day
-- that is not this one. The app sends no day at all, and the row lands on the
-- day the server received it — the same day the card counted.
do $$
declare
  v_rider uuid := '7b1d0000-0000-4000-8000-000000000002';
  v_today date := (now() at time zone 'Africa/Douala')::date;
  v_tomorrow date := v_today + 1;
  v_yesterday date := v_today - 1;
  v_day date;
  v_due integer;
  v_variance integer;
begin
  begin
    insert into public.cash_handovers (rider_id, business_date, amount_fcfa)
    values (v_rider, v_tomorrow, 0);
    raise exception 'a handover for tomorrow was accepted';
  exception
    when sqlstate '22000' then
      null;
  end;

  -- A past day is already settled (or was nobody's to re-file): the row would
  -- burn the unique (rider_id, business_date) slot and stamp a variance the
  -- depot never agreed to.
  begin
    insert into public.cash_handovers (rider_id, business_date, amount_fcfa)
    values (v_rider, v_yesterday, 0);
    raise exception 'a handover for yesterday was accepted';
  exception
    when insufficient_privilege then
      null;
  end;

  insert into public.cash_handovers (rider_id, amount_fcfa)
  values (v_rider, 0);

  select business_date
    into v_day
    from public.cash_handovers
   where rider_id = v_rider;

  if v_day <> v_today then
    raise exception
      'a handover with no day was filed on %, expected the Douala day %',
      v_day, v_today;
  end if;

  -- The row also records the due it was measured against, so a later order
  -- correction reads as a drift instead of a card whose figures do not add up.
  select due_fcfa, variance_fcfa
    into v_due, v_variance
    from public.cash_handovers
   where rider_id = v_rider;

  if v_due <> current_setting('gaztest.today_cash')::integer then
    raise exception
      'the handover stamped due %, expected the day''s %',
      v_due, current_setting('gaztest.today_cash')::integer;
  end if;

  if v_variance <> 0 - v_due then
    raise exception
      'due % and variance % do not add up to the amount handed over',
      v_due, v_variance;
  end if;
end;
$$;

reset role;

-- The depot owner reads the same day from distributor_earnings().
select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '7b1d0000-0000-4000-8000-000000000003',
    'role', 'authenticated'
  )::text,
  true
);

set local role authenticated;

do $$
declare
  v_orders integer;
  v_cash bigint;
  v_commission bigint;
  v_expected integer := current_setting('gaztest.today_cash')::integer;
  v_rate numeric := current_setting('gaztest.depot_commission')::numeric;
begin
  select today_orders, today_cash_fcfa, today_commission_fcfa
    into v_orders, v_cash, v_commission
    from public.distributor_earnings();

  -- Orders received: only the 00:20 order. The two placed the evening before
  -- belong to yesterday in Douala; a UTC-day bucket moved them either side of
  -- its midnight depending on when the check ran.
  if v_orders <> 1 then
    raise exception
      'depot counted % orders today, expected only the 00:20 one', v_orders;
  end if;

  -- Cash and commission follow the delivery, so only the 00:10 delivery is
  -- today's money; the 23:50 one was settled yesterday.
  if v_cash <> v_expected then
    raise exception
      'depot cash today is %, expected %', v_cash, v_expected;
  end if;

  if v_commission <> round(v_expected * v_rate) then
    raise exception
      'depot commission today is %, expected % on %',
      v_commission, round(v_expected * v_rate), v_expected;
  end if;
end;
$$;

reset role;

rollback;
