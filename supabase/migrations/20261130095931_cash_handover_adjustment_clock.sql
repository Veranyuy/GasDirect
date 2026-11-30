-- Corrections are read oldest first, and two can be signed inside one
-- transaction (a fixture, or a repair script). `now()` is the transaction's
-- start time, so both rows would carry the same timestamp and the trail would
-- lose its order; `clock_timestamp()` is the moment each row was written.
alter table public.cash_handover_adjustments
  alter column created_at set default clock_timestamp();
