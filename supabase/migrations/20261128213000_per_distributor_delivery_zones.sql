-- Delivery zones are per depot, not per city.
--
-- `delivery_zones` was created when GazDirect had a single seller and carried a
-- unique index on (lower(city), lower(neighborhood)). The marketplace migration
-- scoped the rows by `distributor_id` but left that index in place, so a second
-- depot in the same city could not add a fee for a neighbourhood the platform
-- depot already covered:
--
--   duplicate key value violates unique constraint
--   "delivery_zones_city_neighborhood_key"
--
-- Every depot sets its own fee for its own neighbourhoods, exactly like the
-- per-depot shop-item names, so the key moves to (distributor_id, neighborhood).
-- The order insert trigger already reads the fee filtered by the order's depot.

drop index if exists public.delivery_zones_city_neighborhood_key;

create unique index if not exists delivery_zones_distributor_neighborhood_key
  on public.delivery_zones (distributor_id, lower(neighborhood));

notify pgrst, 'reload schema';
