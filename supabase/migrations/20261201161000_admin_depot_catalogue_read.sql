-- The Admin Distributor Details sheet counts a depot's published cylinders and
-- delivery zones before approval. Public reads only cover approved depots, and
-- the existing admin policies only update these tables, so a pending depot's
-- catalogue would read as empty. Admins may read it.
drop policy if exists "admins read cylinders" on public.gas_products;
create policy "admins read cylinders"
  on public.gas_products
  for select
  using (app_private.is_active_admin());

drop policy if exists "admins read zones" on public.delivery_zones;
create policy "admins read zones"
  on public.delivery_zones
  for select
  using (app_private.is_active_admin());
