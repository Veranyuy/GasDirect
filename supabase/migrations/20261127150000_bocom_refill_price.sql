-- Bocom 12.5 kg refill: replace the launch placeholder (8,000 FCFA) with the
-- price the fuel is actually sold at. Cameroon fixes a 12.5 kg domestic gas
-- refill at 6,500 FCFA nationwide, and Bocom is listed at 6,500 by retail
-- depots alongside Tradex and Total. Buea traded above homologation during the
-- Aug-Nov 2026 shortage, so confirm the local depot price before launch.
update public.gas_products
set refill_price_fcfa = 6500
where lower(brand) = 'bocom'
  and weight_kg = 12.5;
