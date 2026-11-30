-- A rider may only confirm the handover for the day in progress.
--
-- `cash_handovers.business_date` defaults to the server's Douala day and the
-- stamp trigger refuses a future one, but the insert policy only checked that
-- the row belonged to the signed-in approved rider. A direct REST call could
-- still file a handover for any past date, and `unique (rider_id, business_date)`
-- makes that unrecoverable: the real handover for the day can never be written,
-- and the depot's variance is stamped from a day nobody settled.
--
-- The policy now says what the app actually does. `confirmCashHandover()` sends
-- no day, so the row always lands on today; only a hand-crafted insert could
-- name another one. Back-filling an older day is a depot/admin correction, not
-- something a rider can do from their own account, so it gets no rider policy.
--
-- The future-date guard in `cash_handovers_stamp()` stays as the backstop it
-- was added to be: it answers 22000 rather than an RLS error, and it still
-- holds if a policy is loosened again.

drop policy if exists "rider confirms own handover" on public.cash_handovers;

create policy "rider confirms own handover" on public.cash_handovers
  for insert to authenticated
  with check (
    business_date = (now() at time zone 'Africa/Douala')::date
    and exists (
      select 1
        from public.riders r
       where r.id = cash_handovers.rider_id
         and r.user_id = auth.uid()
         and r.approval_status = 'approved'
    )
  );

comment on policy "rider confirms own handover" on public.cash_handovers is
  'A rider may confirm only their own approved handover, and only for the business day in progress in Douala.';
