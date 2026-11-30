# GazDirect backend

- `migrations/` — reproducible schema, guards, RLS and launch seed, stamped with
  the versions the live project recorded so `db push` is a no-op there.
  `baseline/` holds the full snapshot to restore first on a fresh project; see
  `migrations/README.md` for the remote history.
- `functions/` — `initiate-payment` (sandbox by default, live when provider
  secrets exist), `payment-webhook` (HMAC-verified provider callback) and
  `remove-background` (ApyHub cutouts; needs the `APY_TOKEN` secret).
- `tests/` — transactional checks (stock race, service-area/fee guard, rider
  privacy, order recovery); safe to run against the live project because they
  all roll back.

## Guest-facing RPCs

- `guest_order_rider(p_order_id)` — the assigned rider's name, plate, live
  review average with its count, and live coordinates for the caller's own
  order while it is active (delivered and cancelled orders get nothing), or for
  any order with a valid `x-dispatch-token`. Never returns phone numbers.
- `submit_order_review(p_order_id, p_depot_rating, p_rider_rating, p_comment)`
  — records the one review a delivered order gets. It proves ownership like the
  read policies, refuses an undelivered or foreign order, and takes the depot
  and rider from the order itself. `order_reviews.order_id` is unique, so a
  second review is refused by the table, not the app; the averages in
  `distributor_ratings` / `rider_ratings` are recomputed by trigger and are
  what the app shows instead of the seeded `rating` columns.
- `lookup_guest_order(p_order_code, p_phone)` — recovers an order from its
  `GD-XXXXXX` code plus the phone stored on it, rebinds it to the caller's
  guest id, and rate-limits failures per IP.

## Account deletion

`delete_my_account()` lets a signed-in customer close their own account. It
proves the caller with `auth.uid()`, refuses while a delivery is still active
(and for accounts that own a depot or rider profile, or sit on the admin team),
then deletes their orders — payment intents and reviews follow through cascade
keys — and finally the `auth.users` row, which removes the email, password,
identities and sessions. Orders are deleted rather than anonymised because
`orders.customer_id` has NO ACTION and the order guards pin the owner, address
and phone on client writes. Only `authenticated` may execute it; a guest has no
account and no grant. Orders placed as a guest before signing in only carry the
install's `guest_id`, so they are not linked to the account and are left alone.

The `riders` table is readable only by a dispatch session; the public order
broadcast intentionally omits the rider's phone. Live rider GPS is published on
`rider:<uuid>` only while that rider has an order that is not delivered or
cancelled.

Depots and riders also follow their own topics — `depot:<uuid>` with
`depot_order` and `rider-orders:<uuid>` with `rider_order` — so an open portal
or rider workspace can raise an in-app alert and reload. Those payloads carry
the order id, status, neighbourhood, city and total, never a phone number.

## Password reset links

Recovery emails return to a scheme the app owns:
`com.gazdirect.gazdirect://reset-password` (constant
`kMobilePasswordResetRedirect` in `lib/data/auth_service.dart`, registered in
`android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist`). The
web build keeps returning to its own URL.

Supabase drops a redirect that is not allow-listed and falls back to the Site
URL, which would open the browser instead of the app. Add both under
**Authentication → URL Configuration → Redirect URLs**:

- `com.gazdirect.gazdirect://reset-password` — Android and iOS
- `https://veranyuy.github.io/GasDirect/` — web

Keep the Site URL on the web build; the app sends its own redirect with every
reset request.

## Environment

| Value | Where |
| --- | --- |
| Project ref | `yqbamwkshtofusdnsowy` |
| Region | `eu-central-1` |
| API URL | `https://yqbamwkshtofusdnsowy.supabase.co` |
| Publishable key | Ships in the app (`lib/config/supabase_config.dart`), overridable with `--dart-define` |

Provider credentials, `PAYMENT_WEBHOOK_SECRET`, `APY_TOKEN` and callback URLs are
Supabase Edge Function secrets. They are never committed and never sent to the
client. For `supabase functions serve`, copy `functions/.env.example` to
`functions/.env` (git-ignored) and fill in the token.
