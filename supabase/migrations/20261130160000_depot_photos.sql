-- Depot photos, from the application form onwards.
--
-- `shop-images` only accepts writes from an *approved* depot, which is right
-- for product photos but leaves the application form without anywhere to put
-- the shop-front picture it collects: the depot it belongs to is still pending.
-- A separate public bucket keeps the two rules apart.
--
-- The folder is the depot id and any owner may write it — pending, approved or
-- suspended — because the photo is part of the application and travels with the
-- row. `logo_url` itself is unpinned by distributors_guard_self_service, so the
-- owner can also store the URL on the pending row.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'depot-images',
  'depot-images',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create or replace function app_private.owns_depot_folder(p_folder text)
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
  );
$$;

revoke all on function app_private.owns_depot_folder(text) from public;
grant execute on function app_private.owns_depot_folder(text) to authenticated;

drop policy if exists "depot photos are public" on storage.objects;
create policy "depot photos are public" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'depot-images');

drop policy if exists "depot owners upload depot photos" on storage.objects;
create policy "depot owners upload depot photos" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'depot-images'
    and (
      app_private.is_active_admin()
      or app_private.owns_depot_folder((storage.foldername(name))[1])
    )
  );

drop policy if exists "depot owners replace depot photos" on storage.objects;
create policy "depot owners replace depot photos" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'depot-images'
    and (
      app_private.is_active_admin()
      or app_private.owns_depot_folder((storage.foldername(name))[1])
    )
  )
  with check (
    bucket_id = 'depot-images'
    and (
      app_private.is_active_admin()
      or app_private.owns_depot_folder((storage.foldername(name))[1])
    )
  );

drop policy if exists "depot owners delete depot photos" on storage.objects;
create policy "depot owners delete depot photos" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'depot-images'
    and (
      app_private.is_active_admin()
      or app_private.owns_depot_folder((storage.foldername(name))[1])
    )
  );

comment on function app_private.owns_depot_folder(text) is
  'True when the signed-in account owns the depot whose id names this depot-images folder, approved or not.';
