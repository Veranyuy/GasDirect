-- ---------------------------------------------------------------------------
-- Shop & Extras: several photos per item, the first one is the hero
-- ---------------------------------------------------------------------------
-- A part sells from several angles (front, back, the box), but `shop_items`
-- only had `image_url`. `image_urls` holds the gallery in the vendor's order;
-- `image_url` stays as the hero so every existing reader — the storefront
-- thumbnails, the offline snapshot, the admin console — keeps working.
--
-- The trigger keeps the two in step whichever client writes: the hero always
-- leads the gallery, an empty hero falls back to the gallery's first photo, and
-- a hero saved on its own (the admin console) is folded into the gallery
-- instead of orphaning the angles. Blanks and duplicates are dropped.
--
-- Storage is untouched: photos still live in the public `shop-images` bucket,
-- and a depot may only write or delete inside its own `<distributor_id>/`
-- folder (`app_private.owns_shop_image_folder`).

alter table public.shop_items
  add column if not exists image_urls jsonb not null default '[]'::jsonb;

alter table public.shop_items
  drop constraint if exists shop_items_image_urls_check;
alter table public.shop_items
  add constraint shop_items_image_urls_check
  check (jsonb_typeof(image_urls) = 'array');

create or replace function public.shop_items_sync_photos()
returns trigger
language plpgsql
security definer
set search_path = public, pg_catalog
as $$
declare
  urls text[] := '{}';
  hero text;
  url text;
begin
  -- Trimmed strings only, in the order the gallery was sent, no duplicates.
  for url in
    select btrim(e.value #>> '{}')
    from jsonb_array_elements(coalesce(new.image_urls, '[]'::jsonb)) as e(value)
    where jsonb_typeof(e.value) = 'string'
  loop
    if url <> '' and not (url = any(urls)) then
      urls := urls || url;
    end if;
  end loop;

  hero := nullif(btrim(coalesce(new.image_url, '')), '');
  -- A gallery written without a hero still has one: its first photo.
  if hero is null and coalesce(array_length(urls, 1), 0) > 0 then
    hero := urls[1];
  end if;
  if hero is not null then
    urls := array_prepend(hero, array_remove(urls, hero));
  end if;

  new.image_url := hero;
  new.image_urls := to_jsonb(urls);
  return new;
end;
$$;

revoke all on function public.shop_items_sync_photos()
  from public, anon, authenticated;

drop trigger if exists shop_items_sync_photos on public.shop_items;
create trigger shop_items_sync_photos
  before insert or update on public.shop_items
  for each row execute function public.shop_items_sync_photos();

-- Existing rows keep the photo they already have as a one-photo gallery.
update public.shop_items
  set image_urls = to_jsonb(array[image_url])
  where image_url is not null
    and jsonb_array_length(image_urls) = 0;

comment on column public.shop_items.image_urls is
  'Product photo URLs, hero first; image_url mirrors the first entry.';
