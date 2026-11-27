-- ---------------------------------------------------------------------------
-- Shop & Extras: product photos, wider categories and admin CRUD.
--
-- The storefront still reads `shop_items` with the anon key (available rows
-- only). Adding, editing and deleting rows, and every write to the public
-- `shop-images` bucket, is restricted to active admins.
-- ---------------------------------------------------------------------------

alter table public.shop_items
  add column if not exists image_url text;

-- 'gas_accessory', 'auto_part' and 'general' join the original three so the
-- panel can list gas accessories, car/auto parts and one-off store items.
alter table public.shop_items
  drop constraint if exists shop_items_category_check;
alter table public.shop_items
  add constraint shop_items_category_check
  check (category in (
    'gas_accessory',
    'accessories',
    'kitchen',
    'household',
    'auto_part',
    'general'
  ));

alter table public.shop_items
  drop constraint if exists shop_items_image_url_check;
alter table public.shop_items
  add constraint shop_items_image_url_check
  check (image_url is null or image_url ~* '^https?://');

create index if not exists shop_items_category_idx
  on public.shop_items (category, sort_order);

-- ---------------------------------------------------------------------------
-- Policies: public read of what is on sale, full CRUD for active admins.
-- "shop items readable by everyone" and "admins read all shop items" already
-- exist; the two below complete the admin surface.
-- ---------------------------------------------------------------------------

drop policy if exists "admins add shop items" on public.shop_items;
create policy "admins add shop items" on public.shop_items
  for insert to authenticated
  with check (app_private.is_active_admin());

drop policy if exists "admins delete shop items" on public.shop_items;
create policy "admins delete shop items" on public.shop_items
  for delete to authenticated
  using (app_private.is_active_admin());

-- ---------------------------------------------------------------------------
-- Guard: admins may now change price, stock, availability, category and the
-- photo. Identity, names and position stay pinned, so a stray update cannot
-- rename a product or reshuffle the shelf.
-- ---------------------------------------------------------------------------

create or replace function public.admin_guard_trading_fields()
returns trigger
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
begin
  -- Only admin traffic is constrained here; service-role tooling (migrations,
  -- the catalogue editor in the dashboard) is not.
  if not app_private.is_active_admin() then
    return new;
  end if;

  if tg_table_name = 'gas_products' then
    new.id := old.id;
    new.brand := old.brand;
    new.weight_kg := old.weight_kg;
    new.new_cylinder_price_fcfa := old.new_cylinder_price_fcfa;
    new.accent_hex := old.accent_hex;
    new.sort_order := old.sort_order;

    if new.refill_price_fcfa is null or new.refill_price_fcfa <= 0 then
      raise exception 'the refill price must be positive' using errcode = '22000';
    end if;
  elsif tg_table_name = 'shop_items' then
    new.id := old.id;
    new.name_en := old.name_en;
    new.name_fr := old.name_fr;
    new.sort_order := old.sort_order;
    new.created_at := old.created_at;

    if new.price_fcfa is null or new.price_fcfa <= 0 then
      raise exception 'the price must be positive' using errcode = '22000';
    end if;
    if new.stock_qty is null or new.stock_qty < 0 then
      raise exception 'stock cannot be negative' using errcode = '22000';
    end if;
    if new.image_url = '' then
      new.image_url := null;
    end if;
  elsif tg_table_name = 'delivery_zones' then
    new.id := old.id;
    new.city := old.city;
    new.neighborhood := old.neighborhood;
    new.latitude := old.latitude;
    new.longitude := old.longitude;

    if new.delivery_fee_fcfa is null or new.delivery_fee_fcfa < 0 then
      raise exception 'the delivery fee cannot be negative' using errcode = '22000';
    end if;
  elsif tg_table_name = 'riders' then
    new.id := old.id;
    new.city := old.city;
    new.rating := old.rating;

    if btrim(coalesce(new.full_name, '')) = ''
       or btrim(coalesce(new.phone, '')) = ''
       or btrim(coalesce(new.bike_plate, '')) = '' then
      raise exception 'riders need a name, phone and plate number'
        using errcode = '22000';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.admin_guard_trading_fields()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Storage: one public-read bucket for product photos, written only by admins.
-- 5 MB ceiling and image-only MIME types, matching the app's picker.
-- ---------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'shop-images',
  'shop-images',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "shop images are public" on storage.objects;
create policy "shop images are public" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'shop-images');

drop policy if exists "admins upload shop images" on storage.objects;
create policy "admins upload shop images" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'shop-images' and app_private.is_active_admin());

drop policy if exists "admins overwrite shop images" on storage.objects;
create policy "admins overwrite shop images" on storage.objects
  for update to authenticated
  using (bucket_id = 'shop-images' and app_private.is_active_admin())
  with check (bucket_id = 'shop-images' and app_private.is_active_admin());

drop policy if exists "admins delete shop images" on storage.objects;
create policy "admins delete shop images" on storage.objects
  for delete to authenticated
  using (bucket_id = 'shop-images' and app_private.is_active_admin());
