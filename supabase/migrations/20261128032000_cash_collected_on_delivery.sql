-- Cash collected on delivery.
--
-- "Complete Delivery & Cash Collected" only wrote `order_status`. The cash was
-- in the rider's hand but `orders.payment_status` stayed `pending`, so the
-- customer badge kept showing "Pay on Delivery" on a finished delivery and the
-- order never counted as settled.
--
-- The settlement lives in the database rather than the Flutter client so every
-- closing path - rider console, admin panel and `guest_confirm_delivery()` -
-- records it once, atomically, with the delivered status.

create or replace function public.orders_settle_cash_on_delivery()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
begin
  -- Only a close of a cash-on-delivery order settles it; a wallet order keeps
  -- whatever the payment server recorded.
  if new.order_status = 'delivered'
     and old.order_status is distinct from 'delivered'
     and new.payment_method in ('cash', 'cash_on_delivery')
     and new.payment_status is distinct from 'paid' then
    new.payment_status := 'paid';
  end if;

  return new;
end;
$$;

revoke all on function public.orders_settle_cash_on_delivery()
  from public, anon, authenticated;

-- PostgreSQL fires same-timing triggers in name order, and `orders_settle_cash`
-- sorts after both guards on this table:
--
--   orders_enforce_flow   pins `payment_status` back to the stored value on an
--                         anon/authenticated write, so a client can never send
--                         `paid` early;
--   orders_guard_payment  only accepts pending -> processing -> paid and would
--                         reject the pending -> paid step.
--
-- Both have already run and seen no payment change by the time this trigger
-- executes, so the settlement is written as the final row value and the
-- `orders_broadcast` AFTER trigger publishes `paid` with the delivered status.
drop trigger if exists orders_settle_cash on public.orders;
create trigger orders_settle_cash
  before update on public.orders
  for each row execute function public.orders_settle_cash_on_delivery();

comment on function public.orders_settle_cash_on_delivery() is
  'Marks a cash-on-delivery order paid when it is delivered, so the rider''s "cash collected" step also closes the payment.';

notify pgrst, 'reload schema';
