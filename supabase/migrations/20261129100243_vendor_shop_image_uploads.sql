-- ---------------------------------------------------------------------------
-- Vendor shop photos: an approved depot writes only inside its own folder
-- ---------------------------------------------------------------------------
-- The public `shop-images` bucket is shared by the Admin Panel and every
-- distributor portal. Admin writes are unrestricted by design; a depot used to
-- be allowed to write anywhere in the bucket, so one depot could overwrite
-- another's photo. Writes are now tied to the path: the first folder segment
-- must be the id of an `approved` depot owned by the signed-in account, which
-- is the folder the app uploads into (`<distributor_id>/<stamp>-<slug>.<ext>`).
--
-- The bucket itself keeps the image rules, so they apply to every path:
-- `image/jpeg`, `image/png`, `image/webp` and a 5 MB ceiling.
-- Reads stay public: customers must see the photos without signing in.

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

-- SECURITY DEFINER so the policy can read `public.distributors` without
-- tripping that table's own row security. It answers one question only: does
-- the caller own this approved depot, whose id names the folder?
create or replace function app_private.owns_shop_image_folder(p_folder text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_catalog
as $$
  select exists (
    select 1
    from public.distributors d
    where d.id::text = p_folder
      and d.owner_user_id = auth.uid()
      and d.approval_status = 'approved'
  );
$$;

revoke all on function app_private.owns_shop_image_folder(text) from public;
grant execute on function app_private.owns_shop_image_folder(text)
  to authenticated;

-- Customers keep seeing every product photo.
drop policy if exists "shop images are public" on storage.objects;
create policy "shop images are public" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'shop-images');

-- Replace the earlier admin-only and folder-blind depot policies with one set
-- that covers both writers and checks the depot's folder.
drop policy if exists "admins upload shop images" on storage.objects;
drop policy if exists "admins overwrite shop images" on storage.objects;
drop policy if exists "admins delete shop images" on storage.objects;
drop policy if exists "distributors upload shop images" on storage.objects;
drop policy if exists "distributors overwrite shop images" on storage.objects;
drop policy if exists "distributors delete shop images" on storage.objects;

drop policy if exists "shop image writers insert" on storage.objects;
create policy "shop image writers insert" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'shop-images'
    and (
      app_private.is_active_admin()
      or app_private.owns_shop_image_folder((storage.foldername(name))[1])
    )
  );

drop policy if exists "shop image writers update" on storage.objects;
create policy "shop image writers update" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'shop-images'
    and (
      app_private.is_active_admin()
      or app_private.owns_shop_image_folder((storage.foldername(name))[1])
    )
  )
  with check (
    bucket_id = 'shop-images'
    and (
      app_private.is_active_admin()
      or app_private.owns_shop_image_folder((storage.foldername(name))[1])
    )
  );

drop policy if exists "shop image writers delete" on storage.objects;
create policy "shop image writers delete" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'shop-images'
    and (
      app_private.is_active_admin()
      or app_private.owns_shop_image_folder((storage.foldername(name))[1])
    )
  );

comment on function app_private.owns_shop_image_folder(text) is
  'True when the signed-in account owns the approved depot whose id is this shop-images folder.';
