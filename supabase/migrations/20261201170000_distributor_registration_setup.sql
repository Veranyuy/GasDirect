-- Registering a depot now sets up its whole storefront before the platform
-- owner reviews it: cylinders and refill prices, optional gas equipment, and the
-- delivery zones that price the fee. All of it must land together, so the
-- profile, catalogue and zones are written by one function: a failure keeps
-- nothing behind, and an approved depot is sellable with no extra setup step.
--
-- The catalogue and zone write policies follow the depot's owner rather than an
-- approved depot. A pending depot's rows stay invisible to customers (the public
-- read policies still require an approved depot), but its owner may finish
-- setting up, e.g. attaching the photo picked for an accessory once the rows
-- exist. The owner's verdict, commission and rating stay pinned by the
-- self-service guard, so this changes nothing an admin controls.

drop policy if exists "distributor manages own cylinders" on public.gas_products;
create policy "distributor manages own cylinders" on public.gas_products
  for all to authenticated
  using (app_private.owns_distributor(distributor_id))
  with check (app_private.owns_distributor(distributor_id));

drop policy if exists "distributor manages own shop items" on public.shop_items;
create policy "distributor manages own shop items" on public.shop_items
  for all to authenticated
  using (app_private.owns_distributor(distributor_id))
  with check (app_private.owns_distributor(distributor_id));

drop policy if exists "distributor manages own zones" on public.delivery_zones;
create policy "distributor manages own zones" on public.delivery_zones
  for all to authenticated
  using (app_private.owns_distributor(distributor_id))
  with check (app_private.owns_distributor(distributor_id));

comment on policy "distributor manages own cylinders" on public.gas_products is
  'An owner may prepare the catalogue of their own depot, approved or pending. Customers only read an approved depot''s rows.';

create or replace function public.register_distributor(
  p_profile jsonb,
  p_products jsonb,
  p_zones jsonb,
  p_shop_items jsonb default '[]'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, app_private, pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
  v_depot public.distributors;
  v_name text;
  v_city text;
  v_neighborhood text;
  v_address text;
  v_phone text;
  v_registration text;
  v_products jsonb := coalesce(p_products, '[]'::jsonb);
  v_zones jsonb := coalesce(p_zones, '[]'::jsonb);
  v_items jsonb := coalesce(p_shop_items, '[]'::jsonb);
  v_row jsonb;
  v_brand text;
  v_id uuid;
  v_ids uuid[] := '{}';
  v_count integer := 0;
begin
  if v_uid is null then
    raise exception 'sign in to register a depot' using errcode = '42501';
  end if;

  v_name := btrim(coalesce(p_profile->>'business_name', ''));
  v_city := btrim(coalesce(p_profile->>'city', ''));
  v_neighborhood := btrim(coalesce(p_profile->>'neighborhood', ''));
  v_phone := btrim(coalesce(p_profile->>'phone', ''));
  v_address := coalesce(
    nullif(btrim(coalesce(p_profile->>'depot_address', '')), ''),
    v_neighborhood
  );
  v_registration := nullif(
    btrim(coalesce(p_profile->>'registration_number', '')),
    ''
  );

  if length(v_name) < 2 or length(v_city) < 2 or v_neighborhood = '' then
    raise exception 'the depot needs a name, a city and a neighbourhood'
      using errcode = '22000';
  end if;
  if v_phone !~ '^\+237[0-9]{9}$' then
    raise exception 'the depot needs a valid business phone'
      using errcode = '22000';
  end if;
  if jsonb_typeof(v_products) <> 'array' or jsonb_array_length(v_products) = 0 then
    raise exception 'add at least one cylinder with a refill price'
      using errcode = '22000';
  end if;
  if jsonb_typeof(v_zones) <> 'array' or jsonb_array_length(v_zones) = 0 then
    raise exception 'add at least one delivery zone and fee'
      using errcode = '22000';
  end if;

  -- The guard trigger still pins the verdict, the commission and the rating; the
  -- account and the `pending` status are sent explicitly for the unique owner.
  insert into public.distributors (
    owner_user_id, business_name, city, neighborhood, depot_address, phone,
    registration_number, latitude, longitude, brands_carried, approval_status
  ) values (
    v_uid, v_name, v_city, v_neighborhood, v_address, v_phone,
    v_registration,
    (p_profile->>'latitude')::double precision,
    (p_profile->>'longitude')::double precision,
    coalesce(
      (
        select array_agg(distinct btrim(item->>'brand'))
        from jsonb_array_elements(v_products) as item
        where btrim(coalesce(item->>'brand', '')) <> ''
      ),
      '{}'
    ),
    'pending'
  )
  returning * into v_depot;

  for v_row in select * from jsonb_array_elements(v_products) loop
    v_brand := btrim(coalesce(v_row->>'brand', ''));
    if v_brand = ''
       or coalesce((v_row->>'refill_price_fcfa')::integer, 0) <= 0
       or coalesce((v_row->>'size_kg')::numeric, 0) <= 0 then
      raise exception 'every cylinder needs a brand, a size and a refill price'
        using errcode = '22000';
    end if;
    if coalesce((v_row->>'new_cylinder_price_fcfa')::integer, 0) < 0 then
      raise exception 'a new cylinder price cannot be negative'
        using errcode = '22000';
    end if;

    insert into public.gas_products (
      distributor_id, brand, weight_kg, refill_price_fcfa,
      new_cylinder_price_fcfa, accent_hex, is_available, sort_order
    ) values (
      v_depot.id,
      v_brand,
      (v_row->>'size_kg')::numeric,
      (v_row->>'refill_price_fcfa')::integer,
      nullif((v_row->>'new_cylinder_price_fcfa')::integer, 0),
      case lower(v_brand)
        when 'tradex' then '#1C6DD0'
        when 'total' then '#E23A2E'
        when 'sctm' then '#B0202F'
        when 'bocom' then '#12A150'
        else '#FF5A1F'
      end,
      true,
      100 + v_count
    );
    v_count := v_count + 1;
  end loop;

  v_count := 0;
  for v_row in select * from jsonb_array_elements(v_items) loop
    if btrim(coalesce(v_row->>'name_en', '')) = ''
       or btrim(coalesce(v_row->>'name_fr', '')) = ''
       or coalesce((v_row->>'price_fcfa')::integer, 0) <= 0 then
      raise exception 'every accessory needs a name in both languages and a price'
        using errcode = '22000';
    end if;

    insert into public.shop_items (
      distributor_id, name_en, name_fr, category, price_fcfa, stock_qty,
      is_available, sort_order
    ) values (
      v_depot.id,
      btrim(v_row->>'name_en'),
      btrim(v_row->>'name_fr'),
      coalesce(
        nullif(btrim(coalesce(v_row->>'category', '')), ''),
        'accessories'
      ),
      (v_row->>'price_fcfa')::integer,
      coalesce((v_row->>'stock_qty')::integer, 0),
      true,
      v_count
    )
    returning id into v_id;

    v_ids := v_ids || v_id;
    v_count := v_count + 1;
  end loop;

  for v_row in select * from jsonb_array_elements(v_zones) loop
    if btrim(coalesce(v_row->>'neighborhood', '')) = ''
       or coalesce((v_row->>'delivery_fee_fcfa')::integer, -1) < 0 then
      raise exception 'every delivery zone needs a neighbourhood and a fee'
        using errcode = '22000';
    end if;

    insert into public.delivery_zones (
      distributor_id, city, neighborhood, delivery_fee_fcfa, latitude, longitude
    ) values (
      v_depot.id,
      v_city,
      btrim(v_row->>'neighborhood'),
      (v_row->>'delivery_fee_fcfa')::integer,
      coalesce(
        (v_row->>'latitude')::double precision,
        (p_profile->>'latitude')::double precision
      ),
      coalesce(
        (v_row->>'longitude')::double precision,
        (p_profile->>'longitude')::double precision
      )
    );
  end loop;

  return jsonb_build_object(
    'depot', to_jsonb(v_depot),
    'shop_item_ids', to_jsonb(v_ids)
  );
end;
$$;

revoke all on function public.register_distributor(jsonb, jsonb, jsonb, jsonb)
  from public, anon;
grant execute on function public.register_distributor(jsonb, jsonb, jsonb, jsonb)
  to authenticated;

comment on function public.register_distributor(jsonb, jsonb, jsonb, jsonb) is
  'Registers the signed-in account''s depot with its cylinders, optional gas equipment and delivery zones in one transaction. Requires at least one priced cylinder and one delivery zone, so an approved depot is ready to sell immediately.';

notify pgrst, 'reload schema';
