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
| 20261127224300 | rider mode: `riders.uses_app` + Buea/Limbe city check, `orders.is_tracked` mirrored from the assigned rider, `guest_order_rider` releases the rider phone only for a phone-call delivery, and `guest_confirm_delivery` lets the customer close an on-the-way order |
| 20261128032000 | `orders_settle_cash` marks a cash-on-delivery order `payment_status = 'paid'` when it is delivered, so the rider's "Complete Delivery & Cash Collected" step also closes the payment |
| 20261128150000 | rider registration: `riders.user_id` (one account, one application), `approval_status` (admin-only verdict), `vehicle_type`, `plate_number`, `id_number`; self-service RLS for the applicant, rider-scoped reads/writes on their own deliveries, and `rider_jobs` / `rider_day_summary` for the workspace |
| 20261128200000 | multi-distributor marketplace: `distributors` with approval workflow, `distributor_id` (and `city`) on the catalogue, zones, riders and orders, tenant RLS, and `distributor_earnings()` / `platform_analytics()` |
| 20261128213000 | delivery-zone uniqueness moves to `(distributor_id, neighborhood)`, so two depots in one city can each price the same neighbourhood |
| 20261128214500 | `orders_guard_rider_writes` exempts the depot that owns an order, so the Distributor Portal can assign its own riders (the guard had silently reverted them) |
| 20261129090000 | nationwide cities: the riders' Buea/Limbe check and the distributors' four-city check are replaced by a "city must not be blank" rule, so depots, riders, zones and orders can live in any Cameroonian town |
| 20261129100243 | vendor shop photos: writing to `shop-images` is tied to the path, so an approved depot may insert/update/delete only under `<its distributor_id>/` (admins anywhere); reads stay public and the bucket keeps the image-only 5 MB rules |
| 20261129180000 | post-delivery reviews: `order_reviews` (one per delivered order via a unique `order_id`), written only through `submit_order_review()`, with trigger-maintained `distributor_ratings` / `rider_ratings` so the app shows the real average instead of the seeded `rating` |
| 20261129181000 | `guest_order_rider()` reads the rider's live average and review count from `rider_ratings` |
| 20261129190000 | account deletion: `delete_my_account()` removes the signed-in customer's orders, reviews and `auth.users` row, refusing while a delivery is active or for depot owners, riders and the admin team |
| 20261129200000 | in-app order alerts: `orders_broadcast` also publishes to `depot:<uuid>` and `rider-orders:<uuid>` (events `depot_order` / `rider_order`) so the portal and rider workspace can alert and reload; payloads carry no phone numbers |
| 20261130120000 | daily cash reconciliation: `cash_handovers` (one per rider and business day) whose trigger stamps the day's order count, variance and depot, plus `rider_cash_day()` for the rider's own card |
| 20261130150000 | cash belongs to the delivery day: `orders.delivered_at`, stamped by a trigger and never sent by a client, is what the handover trigger and `rider_cash_day()` bucket in `Africa/Douala` |
| 20261130160000 | one business day: `rider_day_summary()` and `distributor_earnings()` take "today" from `Africa/Douala` and count a delivery on `delivered_at`, so the rider's delivery and cash cards change over together at local midnight; the depot's week columns start on Monday in Douala and count money and commission on that same delivery day |

The catalogue and staff migrations that follow (`brands_tradex_total_bocom`,
`bocom_refill_price`, `admin_panel_roles`, `shop_catalog_images`) carry the
versions the live project recorded for them, listed in the remote history
below.

Run the transactional checks after a fresh deploy:

```sh
psql "$SUPABASE_DB_URL" -f supabase/tests/orders_zone_guard.sql
psql "$SUPABASE_DB_URL" -f supabase/tests/rider_privacy.sql
psql "$SUPABASE_DB_URL" -f supabase/tests/order_recovery.sql
psql "$SUPABASE_DB_URL" -f supabase/tests/order_reviews.sql
psql "$SUPABASE_DB_URL" -f supabase/tests/account_deletion.sql
psql "$SUPABASE_DB_URL" -f supabase/tests/rider_day_summary.sql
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
| 20261127224300 | rider_mode_phone_dispatch |
| 20261128032000 | cash_collected_on_delivery |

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

## Rider mode

`riders.uses_app` separates smartphone riders (live GPS, in-app status
buttons) from phone-call-only riders. Assigning a phone-call rider sets
`orders.is_tracked = false` and the dispatch console/admin panel walks the
order up to `en_route` one step at a time (the flow guard accepts a single
step). The customer then sees the "Order Sent · Rider On the Way" card with
the rider's phone instead of the map, and either the admin or the customer
(`guest_confirm_delivery`) marks it delivered. The rider session is the same
PIN-unlocked dispatch session, so it keeps using `x-dispatch-token`.

## Cash collected on delivery

Completing a cash-on-delivery order used to move only `order_status`, leaving
`payment_status = 'pending'` and the customer badge on "Pay on Delivery" after
the cash was already collected. `orders_settle_cash` now writes `paid` on the
same update that closes the delivery, for every path (rider console, admin
panel, `guest_confirm_delivery`); a wallet order keeps whatever the payment
server recorded.

The trigger is a `before update` trigger named to sort after the two guards:
`orders_enforce_flow` pins `payment_status` back to its stored value on client
writes, and `orders_guard_payment` only accepts pending → processing → paid.
Both have run (and seen no payment change) by the time `orders_settle_cash`
writes, so a client still cannot send `paid` early, and the `orders_broadcast`
after-trigger publishes `paid` together with `delivered`.
