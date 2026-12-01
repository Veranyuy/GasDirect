-- Paid placement on Home, plus the owner contact the platform console shows
-- before approving a depot.

-- The platform console marks a paying depot featured and may give it a short
-- sponsor line. Both are nullable-safe: existing depots start unfeatured.
alter table public.distributors
  add column if not exists is_featured boolean not null default false,
  add column if not exists featured_tagline text;

comment on column public.distributors.is_featured is
  'Platform console only: depots shown in the Home page Featured shelf.';
comment on column public.distributors.featured_tagline is
  'Optional short sponsor line shown under a featured depot on Home.';

-- Owners update their own row, so the self-service guard pins the paid flags
-- to the stored values: only the platform console (an active admin) may change
-- them. Every other rule is unchanged.
create or replace function public.distributors_guard_self_service()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'app_private', 'pg_catalog'
as $function$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or app_private.is_active_admin() then return new; end if;
  if new.owner_user_id is distinct from v_uid then
    raise exception 'a distributor application must belong to the signed-in account' using errcode = '42501';
  end if;
  if tg_op = 'INSERT' then
    new.id := coalesce(new.id, gen_random_uuid());
    new.approval_status := 'pending';
    new.commission_rate := 0.05;
    new.rating := 5.0;
    new.created_at := coalesce(new.created_at, now());
    new.is_featured := false;
    new.featured_tagline := null;
    return new;
  end if;
  new.id := old.id;
  new.owner_user_id := old.owner_user_id;
  new.approval_status := old.approval_status;
  new.commission_rate := old.commission_rate;
  new.rating := old.rating;
  new.created_at := old.created_at;
  new.is_featured := old.is_featured;
  new.featured_tagline := old.featured_tagline;
  if btrim(coalesce(new.business_name, '')) = '' or btrim(coalesce(new.phone, '')) = '' then
    raise exception 'a distributor needs a business name and phone' using errcode = '22000';
  end if;
  return new;
end;
$function$;

-- The depot owner's sign-in email, for the Admin Distributor Details sheet.
-- auth.users is not readable by the client, so the lookup runs as the function
-- owner and answers active admins only.
create or replace function public.admin_distributor_owner_emails()
returns table (distributor_id uuid, email text)
language sql
security definer
set search_path to 'public', 'app_private', 'pg_catalog'
as $function$
  select d.id, u.email::text
  from public.distributors d
  join auth.users u on u.id = d.owner_user_id
  where app_private.is_active_admin()
$function$;

revoke all on function public.admin_distributor_owner_emails() from public;
grant execute on function public.admin_distributor_owner_emails() to authenticated;

-- No index on `is_featured`: the marketplace reads all approved depots in one
-- query and ranks featured ones nearest-first on the client.
