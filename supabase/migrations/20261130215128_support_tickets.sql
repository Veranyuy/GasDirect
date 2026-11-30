-- Customer support tickets for order problems.
--
-- A ticket always belongs to one order. The client supplies the category and
-- the customer's words only: a BEFORE INSERT trigger proves the caller owns
-- the order (same `x-guest-id` capability the orders policies use), then
-- snapshots the order code, depot id/name and the signed-in account. RLS keeps
-- every other customer out, and only an active admin may change a ticket.
--
-- Customers: select their own rows, insert an open ticket on their own order.
-- Admins:   select the whole queue and update status/admin_note.
-- Nobody:   deletes, or edits another customer's ticket.

create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  order_id uuid not null references public.orders(id) on delete cascade,
  order_code text not null default '',
  guest_id text,
  customer_id uuid references auth.users(id) on delete set null,
  customer_name text not null default '',
  customer_phone text not null default '',
  distributor_id uuid references public.distributors(id) on delete set null,
  depot_name text not null default '',
  category text not null check (
    category in (
      'delayed',
      'wrong_item',
      'damaged_seal',
      'rider_issue',
      'refund',
      'other'
    )
  ),
  notes text not null check (char_length(notes) between 1 and 2000),
  status text not null default 'open' check (
    status in ('open', 'in_review', 'resolved')
  ),
  admin_note text,
  resolved_at timestamptz,
  resolved_by uuid references auth.users(id) on delete set null
);

comment on table public.support_tickets is
  'Customer-reported order problems; ownership and depot are filled by trigger.';

create index if not exists support_tickets_created_idx
  on public.support_tickets (created_at desc);

create index if not exists support_tickets_status_idx
  on public.support_tickets (status, created_at desc);

create index if not exists support_tickets_order_idx
  on public.support_tickets (order_id);

-- Ownership, snapshot and status guard ---------------------------------------
--
-- SECURITY DEFINER so the ownership check can read the order even though the
-- guest cannot select another guest's row; the trigger is the only thing that
-- decides what a new ticket may claim.
create or replace function app_private.support_tickets_guard()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_order public.orders%rowtype;
  v_is_admin boolean := app_private.is_active_admin();
begin
  if tg_op = 'INSERT' then
    if new.order_id is null then
      raise exception 'order_required' using errcode = '22023';
    end if;

    select * into v_order from public.orders where id = new.order_id;
    if not found then
      raise exception 'order_not_found' using errcode = 'P0002';
    end if;

    if not v_is_admin
       and v_order.guest_id is distinct from app_private.request_header('x-guest-id') then
      raise exception 'not_order_owner' using errcode = '42501';
    end if;

    -- The order owns these values, never the request body.
    new.order_id := v_order.id;
    new.order_code := 'GD-' || upper(substr(replace(v_order.id::text, '-', ''), 1, 6));
    new.guest_id := v_order.guest_id;
    new.distributor_id := v_order.distributor_id;
    new.depot_name := coalesce(
      (select d.business_name from public.distributors d
        where d.id = v_order.distributor_id),
      ''
    );
    new.customer_id := auth.uid();
    new.customer_name := left(coalesce(new.customer_name, ''), 120);
    new.customer_phone := left(coalesce(new.customer_phone, ''), 32);
    new.status := 'open';
    new.admin_note := null;
    new.resolved_at := null;
    new.resolved_by := null;
    new.created_at := now();
    new.updated_at := now();
    return new;
  end if;

  -- Update: only an active admin reaches the row through RLS, and the guard
  -- refuses an attempt made through a role that bypassed it.
  if not v_is_admin then
    raise exception 'admin_only' using errcode = '42501';
  end if;

  new.order_id := old.order_id;
  new.order_code := old.order_code;
  new.guest_id := old.guest_id;
  new.customer_id := old.customer_id;
  new.customer_name := old.customer_name;
  new.customer_phone := old.customer_phone;
  new.distributor_id := old.distributor_id;
  new.depot_name := old.depot_name;
  new.category := old.category;
  new.notes := old.notes;
  new.created_at := old.created_at;
  new.updated_at := now();

  if new.status = 'resolved' then
    if old.status is distinct from 'resolved' then
      new.resolved_at := now();
      new.resolved_by := auth.uid();
    else
      new.resolved_at := old.resolved_at;
      new.resolved_by := old.resolved_by;
    end if;
  else
    new.resolved_at := null;
    new.resolved_by := null;
  end if;

  return new;
end;
$$;

revoke all on function app_private.support_tickets_guard() from public;

drop trigger if exists support_tickets_guard on public.support_tickets;
create trigger support_tickets_guard
  before insert or update on public.support_tickets
  for each row execute function app_private.support_tickets_guard();

-- RLS -----------------------------------------------------------------------
alter table public.support_tickets enable row level security;

drop policy if exists "customer reads own tickets" on public.support_tickets;
create policy "customer reads own tickets" on public.support_tickets
  for select to anon, authenticated
  using (
    app_private.is_active_admin()
    or (
      guest_id is not null
      and guest_id = (
        nullif(current_setting('request.headers', true), '')::json
        ->> 'x-guest-id'
      )
    )
    or (customer_id is not null and customer_id = auth.uid())
  );

drop policy if exists "customer opens own ticket" on public.support_tickets;
create policy "customer opens own ticket" on public.support_tickets
  for insert to anon, authenticated
  with check (
    order_id is not null
    and status = 'open'
    and admin_note is null
    and resolved_at is null
    and resolved_by is null
    and (customer_id is null or customer_id = auth.uid())
  );

drop policy if exists "admin resolves tickets" on public.support_tickets;
create policy "admin resolves tickets" on public.support_tickets
  for update to authenticated
  using (app_private.is_active_admin())
  with check (app_private.is_active_admin());

-- The app only reads and creates tickets; updates belong to an admin.
revoke all on public.support_tickets from anon, authenticated;
grant select, insert on public.support_tickets to anon, authenticated;
grant update on public.support_tickets to authenticated;
