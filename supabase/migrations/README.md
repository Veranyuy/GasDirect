# Supabase migrations

`baseline/20261127000000_gazdirect_baseline.sql` is a full snapshot of the live
project `yqbamwkshtofusdnsowy` (eu-central-1) taken on 2026-11-27. A fresh
project should be bootstrapped with this file followed by the hardening
migrations below; together they create the launch catalogue, order/payment
guards, dispatch auth, RLS policies, realtime fan-out and the guest recovery
RPCs.

The snapshot sits in `supabase/baseline/` rather than in this directory because
the live project never recorded it as a migration — it was captured from the
running schema. Keeping it outside `migrations/` is what lets `supabase db push`
see every file here as already applied and report nothing pending. Restore the
snapshot by hand only when bootstrapping a fresh project:

```sh
supabase link --project-ref <new-project-ref>
psql "$SUPABASE_DB_URL" -f supabase/baseline/20261127000000_gazdirect_baseline.sql
supabase db push
```

After the baseline, the launch-hardening migrations apply in order:

| version | change |
| --- | --- |
| 20261127003416 | `orders_guard_insert` requires a Buea/Limbe city + neighbourhood match and copies the zone fee (no zero-fee bypass) |
| 20261127003423 | `riders` is dispatch-only; `guest_order_rider` returns the assigned rider's safe fields; broadcasts omit rider phone |
| 20261127003432 | `lookup_guest_order` recovery by code + phone, rebinding, per-IP rate limit |
| 20261127003738 | recovered orders include the product snapshot (real brand/price in the list) |
| 20261127010750 | `guest_order_rider` only returns a rider for active orders; dispatch keeps full access |
| 20261127063451 | `riders_broadcast` only publishes live GPS while the rider is on an active delivery |
| 20261127063459 | `lookup_guest_order` skips the rebind when the order already belongs to the install |
| 20261127071355 | `orders_guard_insert` rejects cash orders with an empty contact number; wallet orders keep their number in the payment flow |
| 20261127072817 | cash contact numbers must be a usable 9-digit Cameroon mobile (+237 / 00237 accepted), mirroring the client's `PaymentPhone.isCameroonNumber` |

The catalogue and staff migrations that follow (`brands_tradex_total_bocom`,
`bocom_refill_price`, `admin_panel_roles`, `shop_catalog_images`) carry the
versions the live project recorded for them, listed in the remote history
below.

Run the transactional checks after a fresh deploy:

```sh
psql "$SUPABASE_DB_URL" -f supabase/tests/orders_zone_guard.sql
psql "$SUPABASE_DB_URL" -f supabase/tests/rider_privacy.sql
psql "$SUPABASE_DB_URL" -f supabase/tests/order_recovery.sql
```

The two Edge Functions live in `../functions/`:

```sh
supabase functions deploy initiate-payment --no-verify-jwt
supabase functions deploy payment-webhook --no-verify-jwt
```

`--no-verify-jwt` is required: the customer app calls `initiate-payment`
anonymously and proves ownership with `x-guest-id`; `payment-webhook` verifies
an HMAC signature instead of a Supabase JWT.

## Remote migration history

These versions are already applied in the live project. They are kept here for
audit only — do not replay them on top of the baseline:

| version | name |
| --- | --- |
| 20261002142502 | products_realtime |
| 20261002154437 | wishlist |
| 20261002163934 | wishlist_realtime |
| 20261002175007 | order_ratings |
| 20261123234131 | gazdirect_catalog_seed_and_rls |
| 20261123235154 | delivery_zones_buea_limbe_only |
| 20261123235203 | restore_buea_zones |
| 20261124000146 | scope_guest_orders_by_guest_header |
| 20261124001612 | phase2_zones_and_clean_orders |
| 20261125221847 | phase3_realtime_tracking_and_dispatch |
| 20261125223319 | phase3_dispatch_guard_checks_jwt_role |
| 20261126041122 | phase4_mobile_money_payments |
| 20261126044056 | phase4_payment_guard_cleanup |
| 20261126200357 | shop_items_and_order_accessories |
| 20261126204742 | accessory_stock_decrement |
| 20261126204820 | accessory_quantity_no_silent_cap |
| 20261126204924 | accessory_stock_single_authority |
| 20261127102202 | brands_tradex_total_bocom |
| 20261127103756 | bocom_refill_price |
| 20261127112306 | admin_panel_roles |
| 20261127120429 | shop_catalog_images |

The first four (`products_realtime`, `wishlist`, `order_ratings`) belong to the
earlier storefront this project inherited. They are not part of the GazDirect
schema and were deliberately folded out of the baseline.

The migration filenames in this directory use the versions above verbatim, so
`supabase db push` against `yqbamwkshtofusdnsowy` finds nothing to apply. Four of
them were first written under hand-picked timestamps and have been re-stamped to
the versions the live project actually recorded, without changing their SQL:

| file | was |
| --- | --- |
| 20261127102202_brands_tradex_total_bocom | 20261127121500 |
| 20261127103756_bocom_refill_price | 20261127150000 |
| 20261127112306_admin_panel_roles | 20261127110000 |
| 20261127120429_shop_catalog_images | 20261127140000 |

## Deliberate differences from the live project

1. **Schema usage**: `anon`/`authenticated` are granted `USAGE` on
   `app_private` so RLS policies can resolve `app_private.is_dispatch()` on a
   fresh project. No table grants are given, so the private tables remain
   unreachable through the API.
2. **Trigger-function grants**: execute is revoked from `public`, `anon` and
   `authenticated` for the trigger helpers. The triggers still run because they
   execute as the function owner.

## Before launch

The baseline seeds the documented dispatch PIN `2370`. Rotate it and re-deploy:

```sql
update app_private.dispatch_settings
   set pin_hash = extensions.crypt('<new-pin>', extensions.gen_salt('bf')),
       updated_at = now();
```

Mobile money secrets (`MTN_MOMO_*`, `ORANGE_MONEY_*`, `PAYMENT_WEBHOOK_SECRET`)
belong in Supabase → Edge Functions → Secrets, never in this repository.
