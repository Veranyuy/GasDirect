-- The depot's and admin's cash reports need "today" from the server too.
--
-- `DistributorGateway.cashDay()` and `AdminGateway.cashDay()` defaulted to
-- `DateTime.now()` and turned that into a UTC window over `delivered_at`. A
-- device set to UTC is still on yesterday's date between 23:00 and midnight in
-- Douala, so a delivery closed at 00:10 local fell outside the window and
-- silently disappeared from the depot's cash report — the same boundary
-- `rider_day_summary()` and `distributor_earnings()` already take from
-- `Africa/Douala`.
--
-- `business_day()` is that day in one place: a client reads it once and builds
-- the day's window from it, so neither side derives the depot calendar from the
-- phone. It reads only the clock and touches no table.

create or replace function public.business_day()
returns date
language sql
stable
parallel safe
security invoker
set search_path = public, pg_catalog
as $$
  select (now() at time zone 'Africa/Douala')::date;
$$;

revoke all on function public.business_day() from public, anon;
grant execute on function public.business_day() to authenticated;

comment on function public.business_day() is
  'The current business day in Africa/Douala, so a client never derives the depot calendar from its own clock.';
