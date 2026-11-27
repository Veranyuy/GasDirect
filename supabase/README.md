# GazDirect backend

- `migrations/` — reproducible schema, guards, RLS and launch seed. Start with
  the baseline; see `migrations/README.md` for the remote history.
- `functions/` — `initiate-payment` (sandbox by default, live when provider
  secrets exist) and `payment-webhook` (HMAC-verified provider callback).
- `tests/accessory_stock.sql` — transactional stock race/restock check; safe to
  run against the live project because it rolls back.

## Environment

| Value | Where |
| --- | --- |
| Project ref | `yqbamwkshtofusdnsowy` |
| Region | `eu-central-1` |
| API URL | `https://yqbamwkshtofusdnsowy.supabase.co` |
| Publishable key | Ships in the app (`lib/config/supabase_config.dart`), overridable with `--dart-define` |

Provider credentials, `PAYMENT_WEBHOOK_SECRET` and callback URLs are Supabase
Edge Function secrets. They are never committed and never sent to the client.
