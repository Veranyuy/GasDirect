-- Depots pin their exact spot at registration, and the tax ID stays optional.
--
-- Until now a depot had coordinates only through its delivery zones, so a
-- customer's distance was measured to the nearest neighbourhood the depot
-- published rather than to the depot itself. The application form now captures
-- the owner's GPS fix ("Use current location") and stores it here; a depot that
-- does not share a fix keeps null coordinates and is still placed by its zones.
--
-- The business registration number (NIU / RCCM) is optional: a small depot often
-- trades before it is registered, so blank submissions are stored as null.
-- `registration_number` was already nullable and has no length constraint — this
-- migration pins that down and clears any empty string an older client wrote,
-- because `''` is neither a real registration nor a clean absence.

alter table public.distributors
  add column if not exists latitude double precision,
  add column if not exists longitude double precision;

comment on column public.distributors.latitude is
  'The exact latitude the owner pinned when they registered, or null when the depot is placed only by its delivery zones.';
comment on column public.distributors.longitude is
  'The exact longitude the owner pinned when they registered, or null.';
comment on column public.distributors.registration_number is
  'Optional business registration / tax ID (NIU / RCCM). Null when the depot has not provided one.';

-- A pin is only meaningful as a pair, and it must be a real coordinate.
alter table public.distributors
  drop constraint if exists distributors_pin_pair;
alter table public.distributors
  add constraint distributors_pin_pair
  check ((latitude is null) = (longitude is null));

alter table public.distributors
  drop constraint if exists distributors_latitude_range;
alter table public.distributors
  add constraint distributors_latitude_range
  check (latitude is null or (latitude >= -90 and latitude <= 90));

alter table public.distributors
  drop constraint if exists distributors_longitude_range;
alter table public.distributors
  add constraint distributors_longitude_range
  check (longitude is null or (longitude >= -180 and longitude <= 180));

-- Idempotent: the column starts nullable, and a later migration must not be able
-- to make a blank registration block an application.
alter table public.distributors
  alter column registration_number drop not null;

update public.distributors
   set registration_number = null
 where registration_number is not null
   and btrim(registration_number) = '';

-- The storefront reads approved depots with their pinned spot, so a customer's
-- nearest-first list can use it without a second round trip.
create index if not exists distributors_pinned_idx
  on public.distributors (approval_status, city)
  where latitude is not null;
