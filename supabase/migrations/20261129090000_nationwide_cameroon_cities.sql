-- GazDirect now operates nationwide.
--
-- The launch schema pinned `city` to Buea/Limbe on riders and to four cities on
-- distributors, so a depot, rider or zone anywhere else in Cameroon was refused
-- by the database even when the app allowed it. The app treats `city` as free
-- text — any town, picked from the curated list or typed by hand — so the
-- database only insists that a city is present.

alter table public.distributors
  drop constraint if exists distributors_city_check;
alter table public.riders
  drop constraint if exists riders_city_check;
alter table public.delivery_zones
  drop constraint if exists delivery_zones_city_check;
alter table public.orders
  drop constraint if exists orders_city_check;

alter table public.distributors
  drop constraint if exists distributors_city_not_blank;
alter table public.distributors
  add constraint distributors_city_not_blank check (btrim(city) <> '');

alter table public.riders
  drop constraint if exists riders_city_not_blank;
alter table public.riders
  add constraint riders_city_not_blank check (btrim(city) <> '');

alter table public.delivery_zones
  drop constraint if exists delivery_zones_city_not_blank;
alter table public.delivery_zones
  add constraint delivery_zones_city_not_blank check (btrim(city) <> '');
