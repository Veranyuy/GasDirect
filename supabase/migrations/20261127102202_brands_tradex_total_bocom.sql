-- Catalogue brands for launch: Tradex, TotalEnergies and Bocom.
--
-- SCTM is retired from ordering but not deleted: historical orders reference
-- its `gas_products` row, so it is only hidden from the customer catalogue.
-- Bocom's refill price is a launch placeholder - correct it in Admin Panel >
-- Stock before publishing, which is a single field edit.

insert into public.gas_products
  (brand, weight_kg, refill_price_fcfa, accent_hex, is_available, sort_order)
select 'Bocom', 12.5, 8000, '#12A150', true, 4
where not exists (
  select 1 from public.gas_products p where lower(p.brand) = 'bocom'
);

update public.gas_products
   set is_available = false
 where lower(brand) = 'sctm';

-- Keep a deterministic carousel order: Tradex 12.5, Total 12.5, Bocom 12.5,
-- then the 6 kg Tradex.
update public.gas_products
   set sort_order = 5
 where lower(brand) = 'tradex' and weight_kg = 6;

notify pgrst, 'reload schema';
