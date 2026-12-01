# GazDirect

Gas cylinder refill and household extras delivery across Cameroon.
Flutter app backed by Supabase (project `yqbamwkshtofusdnsowy`, eu-central-1).

## Run

```sh
flutter pub get
flutter run -d chrome        # local preview (geolocator needs localhost/HTTPS)
flutter run -d <device>
```

## Local web preview

Pages publishes from `https://veranyuy.github.io/GasDirect/`, so
`.github/workflows/deploy-pages.yml` builds the bundle with
`--base-href "/GasDirect/"`. That bundle is only valid under `/GasDirect/`:
serving it from a root-path server (say `python -m http.server` in `build/web`)
makes the browser request `/GasDirect/flutter_bootstrap.js`, get a 404, and paint
a blank page with no console error.

One command builds and serves a working local preview:

```sh
./scripts/preview_web.sh                      # builds with base "/", serves http://127.0.0.1:8099
PREVIEW_PORT=8181 ./scripts/preview_web.sh    # another port
./scripts/preview_web.sh --build-only         # only rebuild build/web
```

It always rebuilds `build/web` with base `/`, then reads the base declared by
the built `index.html` and refuses to serve anything but `/`, printing the base
it found. It stops before building if the port is already taken by an older
preview, and serves through `python3`, `python` or `npx http-server`, whichever
actually works. The Pages workflow is never touched: CI keeps building with
`/GasDirect/`.

## Launch switches

Mobile money is off by default for the cash-on-delivery launch. Checkout shows
MTN MoMo and Orange Money as "Coming soon"; the payment architecture is intact.

```sh
# enable the sandbox/live wallet flow
flutter run --dart-define=ENABLE_MOBILE_MONEY=true
```

Release builds never use the demo catalogue or demo orders. Without a network
they show the last successfully saved snapshot and a localized offline banner;
a fresh install shows a "Catalogue unavailable" retry card instead.

## Checks

```sh
flutter analyze
flutter test
```

## Push notifications

The app ships push-ready but silent: `FirebasePushGateway.create()` returns a
disabled gateway when there is no Firebase configuration, so ordering, tracking
and in-app alerts work exactly as before. Once configured, the device token is
stored in `device_push_tokens` and the `send-push-notification` Edge Function
sends EN/FR notifications for depot accepted, depot declined, rider picked up,
out for delivery and delivered. Taps open the order's tracking screen; a refill
nudge opens the prefilled checkout. Permission is asked once, after the first
placed order or when refill reminders are enabled (Android 13+ and iOS).

### 2-step Firebase setup

1. **Add the Firebase apps to the Flutter project.** In the Firebase console,
   create a project, then add an Android app with the package
   `com.gazdirect.gazdirect` and (optionally) an iOS app with the same bundle
   id. Download `google-services.json` into `android/app/` and
   `GoogleService-Info.plist` into `ios/Runner/`. `flutterfire configure` does
   the same two drops. Rebuild the app; nothing else in the code changes.
2. **Give the Edge Function a sender.** Firebase console → Project settings →
   Service accounts → **Generate new private key**. Store the downloaded JSON as
   a Supabase secret, then deploy the function:

   ```sh
   supabase secrets set FIREBASE_SERVICE_ACCOUNT_JSON="$(cat service-account.json)"
   supabase functions deploy send-push-notification --no-verify-jwt
   ```

   `--no-verify-jwt` is deliberate: the caller is the `orders_push_notify`
   trigger through `pg_net`, which has no user token. The function trusts only
   `order_id`, derives the copy and recipients from the database, and writes each
   `(order, event)` once into `push_deliveries`, so a repeated call cannot send a
   second notification or choose the words.

### Web

The web build has no `google-services.json`, so the same Firebase project is
passed as `--dart-define` flags, plus a VAPID key for FCM:

```sh
flutter build web --dart-define=FIREBASE_API_KEY=... \
  --dart-define=FIREBASE_APP_ID=... --dart-define=FIREBASE_PROJECT_ID=... \
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=... \
  --dart-define=FIREBASE_VAPID_KEY=...
```

Without those flags the web build stays on in-app alerts, exactly like an
unconfigured mobile build. Web push also needs a
`web/firebase-messaging-sw.js` service worker before FCM can deliver in the
background; until it is added, `getToken` fails quietly and nothing is
registered.

## Android release signing

1. Create the upload keystore (see `android/key.properties.example`).
2. Copy `android/key.properties.example` to `android/key.properties` and fill it.
3. `flutter build appbundle --release`

`android/key.properties`, `*.jks` and `*.keystore` are git-ignored. Without the
properties file Gradle falls back to debug signing, which is fine for local
release runs but not for Play.

## Backend

`supabase/migrations/` contains a reproducible baseline and the remote
migration history; `supabase/functions/` contains the four Edge Functions,
including the ApyHub profile-photo cutout and the localized push sender. See
`supabase/README.md` for deployment, secrets and dispatch PIN rotation.
