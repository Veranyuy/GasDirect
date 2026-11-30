-- ---------------------------------------------------------------------------
-- Account deletion: the signed-in customer closes their own account
-- ---------------------------------------------------------------------------
-- Nothing customer-owned is writable from the client, so deletion runs as the
-- owner: a SECURITY DEFINER function that proves the caller with `auth.uid()`,
-- then deletes the customer's orders — payment intents and reviews follow them
-- through cascade keys — and finally the `auth.users` row, which takes the
-- email, password, identities and sessions with it.
--
-- Orders are deleted rather than anonymised: `orders.customer_id` has NO ACTION
-- on delete, and the update guards pin the owner, address and phone on every
-- client-shaped write, so a scrubbed order could not be written through this
-- API at all. A delivery still on the road must be finished or cancelled first,
-- so dispatch never loses an order mid-run.
--
-- Team accounts and business identities are refused: deleting the auth row
-- would leave an ownerless depot, a rider profile or an admin_users entry
-- behind, so those accounts close through support instead.
--
-- The app maps the three SQLSTATEs this raises (see `_deletionFailure` in
-- `lib/data/auth_service.dart`): 42501 no session, 55000 linked account,
-- 22000 delivery still active.

drop function if exists public.delete_my_account();

create function public.delete_my_account()
returns boolean
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'sign in to delete your account' using errcode = '42501';
  end if;

  if app_private.is_active_admin()
     or exists (select 1 from public.distributors where owner_user_id = v_uid)
     or exists (select 1 from public.riders where user_id = v_uid) then
    raise exception 'this account is linked to a depot, a rider profile or the admin team'
      using errcode = '55000';
  end if;

  if exists (
       select 1
         from public.orders
        where customer_id = v_uid
          and coalesce(order_status, '') not in ('delivered', 'cancelled')
     ) then
    raise exception 'finish or cancel your deliveries before deleting your account'
      using errcode = '22000';
  end if;

  -- Orders take their payment intents and reviews with them, and the review
  -- trigger moves the depot and rider averages back. Deleting an account that
  -- is already gone is a no-op, so a stale session still ends cleanly.
  delete from public.orders where customer_id = v_uid;
  delete from auth.users where id = v_uid;

  return true;
end;
$$;

revoke all on function public.delete_my_account() from public, anon, authenticated;
grant execute on function public.delete_my_account() to authenticated;

comment on function public.delete_my_account() is
  'Deletes the signed-in customer''s account: their orders with the payment intents and reviews that follow, then the auth user. Refuses while a delivery is active, or when the account runs a depot, a rider profile or the admin team.';

notify pgrst, 'reload schema';
