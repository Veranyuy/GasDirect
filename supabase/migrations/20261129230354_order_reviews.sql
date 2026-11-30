-- ---------------------------------------------------------------------------
-- Post-delivery reviews: one per delivered order, averaged onto depot + rider
-- ---------------------------------------------------------------------------
-- A review belongs to the order that earned it: `order_id` is unique, so the
-- database — not the app — is what stops a second review for the same
-- delivery. Guests hold no INSERT policy on the table; the only way in is
-- `submit_order_review()`, which proves ownership with the same `x-guest-id`
-- header the read policies use (or the signed-in `auth.uid()`), requires the
-- order to be delivered, and takes the order's own depot and rider.
--
-- Scores live in two small summary tables rather than in `distributors.rating`
-- / `riders.rating`: those columns are pinned by the self-service guards (so
-- an owner cannot rate their own business), and rewriting the guards would be
-- a much wider change. The seeded value is therefore never displayed: a
-- subject with no row in `*_ratings` has no rating yet.
--
-- The summary tables are read by the app; only the trigger writes them.

create table if not exists public.order_reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  distributor_id uuid not null
    references public.distributors(id) on delete cascade,
  rider_id uuid references public.riders(id) on delete set null,
  guest_id text,
  customer_id uuid references auth.users(id) on delete set null,
  depot_rating smallint not null check (depot_rating between 1 and 5),
  rider_rating smallint check (rider_rating between 1 and 5),
  comment text check (comment is null or char_length(comment) <= 500),
  created_at timestamptz not null default now()
);

create index if not exists order_reviews_distributor_idx
  on public.order_reviews (distributor_id);
create index if not exists order_reviews_rider_idx
  on public.order_reviews (rider_id);

create table if not exists public.distributor_ratings (
  distributor_id uuid primary key
    references public.distributors(id) on delete cascade,
  rating numeric(2,1) not null check (rating between 1 and 5),
  review_count integer not null check (review_count > 0),
  updated_at timestamptz not null default now()
);

create table if not exists public.rider_ratings (
  rider_id uuid primary key references public.riders(id) on delete cascade,
  rating numeric(2,1) not null check (rating between 1 and 5),
  review_count integer not null check (review_count > 0),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Averages
-- ---------------------------------------------------------------------------
-- Rewritten from scratch on every review change: a recalculated row is cheap
-- and always agrees with the reviews, including after a review is removed.

create or replace function app_private.refresh_depot_rating(p_id uuid)
returns void
language sql
security definer
set search_path = public, app_private, pg_catalog
as $$
  delete from public.distributor_ratings where distributor_id = p_id;

  insert into public.distributor_ratings (
    distributor_id, rating, review_count, updated_at
  )
  select r.distributor_id,
         round(avg(r.depot_rating)::numeric, 1),
         count(*)::integer,
         now()
    from public.order_reviews r
   where r.distributor_id = p_id
   group by r.distributor_id;
$$;

create or replace function app_private.refresh_rider_rating(p_id uuid)
returns void
language sql
security definer
set search_path = public, app_private, pg_catalog
as $$
  delete from public.rider_ratings where rider_id = p_id;

  insert into public.rider_ratings (rider_id, rating, review_count, updated_at)
  select r.rider_id,
         round(avg(r.rider_rating)::numeric, 1),
         count(r.rider_rating)::integer,
         now()
    from public.order_reviews r
   where r.rider_id = p_id
     and r.rider_rating is not null
   group by r.rider_id;
$$;

revoke all on function app_private.refresh_depot_rating(uuid)
  from public, anon, authenticated;
revoke all on function app_private.refresh_rider_rating(uuid)
  from public, anon, authenticated;

create or replace function public.order_reviews_sync_ratings()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
begin
  if tg_op = 'DELETE' then
    perform app_private.refresh_depot_rating(old.distributor_id);
    perform app_private.refresh_rider_rating(old.rider_id);
    return old;
  end if;

  perform app_private.refresh_depot_rating(new.distributor_id);
  perform app_private.refresh_rider_rating(new.rider_id);

  -- A moved review must leave its previous subject's average behind.
  if tg_op = 'UPDATE' then
    if new.distributor_id is distinct from old.distributor_id then
      perform app_private.refresh_depot_rating(old.distributor_id);
    end if;
    if new.rider_id is distinct from old.rider_id then
      perform app_private.refresh_rider_rating(old.rider_id);
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.order_reviews_sync_ratings()
  from public, anon, authenticated;

drop trigger if exists order_reviews_sync_ratings on public.order_reviews;
create trigger order_reviews_sync_ratings
  after insert or update or delete on public.order_reviews
  for each row execute function public.order_reviews_sync_ratings();

-- ---------------------------------------------------------------------------
-- The one write path
-- ---------------------------------------------------------------------------

drop function if exists public.submit_order_review(uuid, integer, integer, text);

create function public.submit_order_review(
  p_order_id uuid,
  p_depot_rating integer,
  p_rider_rating integer default null,
  p_comment text default null
)
returns boolean
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_order public.orders;
  v_uid uuid := auth.uid();
  v_rider_rating integer;
  v_comment text := nullif(btrim(coalesce(p_comment, '')), '');
begin
  -- Locked so a delivery confirmation racing this call cannot slip between the
  -- delivered check and the insert.
  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'order not found' using errcode = '22000';
  end if;

  if not (
    (
      v_order.guest_id is not null
      and v_order.guest_id = app_private.request_header('x-guest-id')
    )
    or (v_order.customer_id is not null and v_order.customer_id = v_uid)
  ) then
    raise exception 'not your order' using errcode = '42501';
  end if;

  if coalesce(v_order.order_status, '') <> 'delivered' then
    raise exception 'you can review an order once it is delivered'
      using errcode = '22000';
  end if;

  if v_order.distributor_id is null then
    raise exception 'this order has no depot to review' using errcode = '22000';
  end if;

  if p_depot_rating is null or p_depot_rating not between 1 and 5 then
    raise exception 'rate the depot between 1 and 5' using errcode = '22000';
  end if;

  if p_rider_rating is not null and p_rider_rating not between 1 and 5 then
    raise exception 'rate the rider between 1 and 5' using errcode = '22000';
  end if;

  if v_comment is not null and char_length(v_comment) > 500 then
    raise exception 'keep the review under 500 characters'
      using errcode = '22000';
  end if;

  -- An order with no rider (extras carried by the depot itself) has nobody to
  -- rate, whatever the client sent.
  v_rider_rating := case
    when v_order.rider_id is null then null
    else p_rider_rating
  end;

  begin
    insert into public.order_reviews (
      order_id, distributor_id, rider_id, guest_id, customer_id,
      depot_rating, rider_rating, comment
    ) values (
      v_order.id, v_order.distributor_id, v_order.rider_id,
      v_order.guest_id, v_order.customer_id,
      p_depot_rating, v_rider_rating, v_comment
    );
  exception
    when unique_violation then
      raise exception 'this order is already reviewed' using errcode = '23505';
  end;

  return true;
end;
$$;

revoke all on function public.submit_order_review(uuid, integer, integer, text)
  from public;
grant execute on function public.submit_order_review(uuid, integer, integer, text)
  to anon, authenticated;

comment on function public.submit_order_review(uuid, integer, integer, text) is
  'Records the single review of a delivered order owned by the caller; scrolls the depot and rider averages forward.';

-- ---------------------------------------------------------------------------
-- Reads
-- ---------------------------------------------------------------------------

alter table public.order_reviews enable row level security;
alter table public.distributor_ratings enable row level security;
alter table public.rider_ratings enable row level security;

drop policy if exists "owner reads own review" on public.order_reviews;
create policy "owner reads own review" on public.order_reviews
  for select to anon, authenticated
  using (
    (
      guest_id is not null
      and guest_id =
        nullif(current_setting('request.headers', true), '')::json->>'x-guest-id'
    )
    or (customer_id is not null and customer_id = auth.uid())
    or app_private.is_active_admin()
    or app_private.owns_distributor(distributor_id)
  );

drop policy if exists "ratings readable by everyone" on public.distributor_ratings;
create policy "ratings readable by everyone" on public.distributor_ratings
  for select to anon, authenticated using (true);

drop policy if exists "rider ratings readable by everyone" on public.rider_ratings;
create policy "rider ratings readable by everyone" on public.rider_ratings
  for select to anon, authenticated using (true);

grant select on public.order_reviews, public.distributor_ratings,
  public.rider_ratings to anon, authenticated;

-- No direct writes: reviews go through the RPC, summaries through the trigger.
revoke insert, update, delete on public.order_reviews
  from anon, authenticated;
revoke insert, update, delete on public.distributor_ratings
  from anon, authenticated;
revoke insert, update, delete on public.rider_ratings
  from anon, authenticated;

notify pgrst, 'reload schema';
