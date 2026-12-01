-- ---------------------------------------------------------------------------
-- Let the two answer RPCs through the flow guard
-- ---------------------------------------------------------------------------
-- `orders_enforce_flow` decides who is a client from `auth.role()`, which reads
-- the JWT claims even inside a SECURITY DEFINER function. Every real call
-- carries a token, so the guard treated `accept_depot_order` /
-- `decline_depot_order` as client writes and pinned the answer columns back to
-- their old values: a decline stored `cancelled` with no reason at all.
--
-- A transaction-local flag, the same pattern `app.guest_recovery` uses, marks
-- the one update those RPCs make after they have proved ownership and the
-- waiting state under a row lock. PostgREST clients cannot set an `app.*`
-- setting, so the exemption cannot be reached from the outside.

create or replace function public.orders_enforce_flow()
returns trigger
language plpgsql
security definer
set search_path = app_private, public, pg_catalog
as $$
declare
  v_old_rank integer := app_private.order_status_rank(old.order_status);
  v_new_rank integer := app_private.order_status_rank(new.order_status);
begin
  -- Only the depot answer RPCs raise this, and only for their own update.
  if coalesce(current_setting('app.depot_answer', true), '') = 'on' then
    return new;
  end if;

  if current_user not in ('anon', 'authenticated')
     and coalesce(auth.role(), '') not in ('anon', 'authenticated') then
    return new;
  end if;

  new.id := old.id;
  new.customer_id := old.customer_id;
  new.guest_id := old.guest_id;
  new.product_id := old.product_id;
  new.order_type := old.order_type;
  new.quantity := old.quantity;
  new.accessory_items := old.accessory_items;
  new.distributor_id := old.distributor_id;
  new.city := old.city;
  new.neighborhood := old.neighborhood;
  new.landmark_note := old.landmark_note;
  new.delivery_lat := old.delivery_lat;
  new.delivery_lng := old.delivery_lng;
  new.subtotal_fcfa := old.subtotal_fcfa;
  new.delivery_fee_fcfa := old.delivery_fee_fcfa;
  new.total_fcfa := old.total_fcfa;
  new.payment_method := old.payment_method;
  new.payment_status := old.payment_status;
  new.customer_phone := old.customer_phone;
  new.created_at := old.created_at;
  new.decline_code := old.decline_code;
  new.decline_note := old.decline_note;
  new.declined_at := old.declined_at;
  new.declined_by := old.declined_by;

  if new.order_status is not distinct from old.order_status then
    return new;
  end if;

  if new.order_status = 'cancelled' then
    if old.order_status = 'delivered' then
      raise exception 'delivered orders cannot be cancelled' using errcode = '22000';
    end if;
    return new;
  end if;

  if new.order_status = 'confirmed'
     and old.order_status in ('pending', 'confirming') then
    return new;
  end if;

  if v_old_rank is null or v_new_rank is null or v_new_rank <> v_old_rank + 1 then
    raise exception 'invalid order status transition: % -> %', old.order_status, new.order_status
      using errcode = '22000';
  end if;

  return new;
end;
$$;

revoke all on function public.orders_enforce_flow() from public, anon, authenticated;

create or replace function public.accept_depot_order(p_order_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_order public.orders;
begin
  select * into v_order
    from public.orders
   where id = p_order_id
   for update;

  if not found then
    raise exception 'order not found' using errcode = '22000';
  end if;

  if not (
    app_private.is_active_admin()
    or (
      app_private.owns_distributor(v_order.distributor_id)
      and app_private.distributor_is_approved(v_order.distributor_id)
    )
  ) then
    raise exception 'not your depot order' using errcode = '42501';
  end if;

  if v_order.order_status is null
     or v_order.order_status not in ('pending', 'confirming') then
    raise exception 'order already answered' using errcode = '22000';
  end if;

  perform set_config('app.depot_answer', 'on', true);
  update public.orders
     set order_status = 'confirmed'
   where id = p_order_id;
  perform set_config('app.depot_answer', 'off', true);

  return true;
end;
$$;

revoke all on function public.accept_depot_order(uuid) from public;
grant execute on function public.accept_depot_order(uuid) to authenticated;

create or replace function public.decline_depot_order(
  p_order_id uuid,
  p_code text,
  p_note text default null
)
returns boolean
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_order public.orders;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  select * into v_order
    from public.orders
   where id = p_order_id
   for update;

  if not found then
    raise exception 'order not found' using errcode = '22000';
  end if;

  if not (
    app_private.is_active_admin()
    or (
      app_private.owns_distributor(v_order.distributor_id)
      and app_private.distributor_is_approved(v_order.distributor_id)
    )
  ) then
    raise exception 'not your depot order' using errcode = '42501';
  end if;

  if p_code is null
     or p_code not in ('out_of_stock', 'closing_soon', 'no_rider', 'other') then
    raise exception 'unknown decline reason' using errcode = '22000';
  end if;

  if p_code = 'other' and (v_note is null or length(v_note) < 4) then
    raise exception 'a note is required for another reason' using errcode = '22000';
  end if;

  if v_note is not null then
    v_note := left(v_note, 280);
  end if;

  if v_order.order_status is null
     or v_order.order_status not in ('pending', 'confirming') then
    raise exception 'order already answered' using errcode = '22000';
  end if;

  -- The cancelled transition makes `orders_restock_cancelled` put reserved
  -- extras back on the shelf.
  perform set_config('app.depot_answer', 'on', true);
  update public.orders
     set order_status = 'cancelled',
         decline_code = p_code,
         decline_note = v_note,
         declined_at = now(),
         declined_by = auth.uid()
   where id = p_order_id;
  perform set_config('app.depot_answer', 'off', true);

  return true;
end;
$$;

revoke all on function public.decline_depot_order(uuid, text, text) from public;
grant execute on function public.decline_depot_order(uuid, text, text) to authenticated;

notify pgrst, 'reload schema';
