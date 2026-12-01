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

## Rider live tracking

An approved smartphone rider is tracked only while they are **on shift with an
active delivery**. Android runs a `location` foreground service with a
persistent notification (“GazDirect — Live delivery tracking active” / “Suivi de
livraison actif”), so fixes keep arriving when the screen is locked or the rider
switches apps. iOS uses `UIBackgroundModes: location` with background updates
and the blue location indicator. Tracking starts when a rider is online and
`riderJobs()` shows a live delivery, and stops when the last delivery is
delivered, when the rider goes off shift, or on sign-out. Switching the app to
French restarts the stream so the notification switches language too.

Web and desktop builds never start the stream: the rider workspace still loads
and advances deliveries with in-app alerts, and nothing throws.

The permissions are declared in `android/app/src/main/AndroidManifest.xml`
(`ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`,
`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `POST_NOTIFICATIONS`,
`WAKE_LOCK`) and `ios/Runner/Info.plist` (`NSLocationWhenInUseUsageDescription`,
`NSLocationAlwaysAndWhenInUseUsageDescription`, `NSLocationAlwaysUsageDescription`,
`UIBackgroundModes` → `location`). English prompts live in `Info.plist`, French
in `ios/Runner/fr.lproj/InfoPlist.strings`. Play Console requires the
background-location declaration for `ACCESS_BACKGROUND_LOCATION`; Apple requires
the “Always” choice, which the rider grants in Settings when the system asks.

## Crash reports

`FlutterError.onError` and `PlatformDispatcher.instance.onError` feed one
`ErrorReporter`: it strips phone numbers, e-mail addresses, bearer tokens and
JWTs, deduplicates an identical error for a minute, caps a crash loop at 20
reports per five minutes, then inserts into `app_error_logs`. The table's
trigger re-sanitizes server-side, clamps every field, attaches the caller's
account or guest identity and silently drops more than 30 rows a minute. Clients
can only insert; admins read the rows through RLS. `send-push-notification` also
writes its critical failures there with `platform = 'edge'`.

Sentry is optional and needs no extra package: pass a DSN define and the same
reports are forwarded as Sentry envelopes in parallel.

```sh
flutter build web --dart-define=SENTRY_DSN=https://key@sentry.example.com/42 \
  --dart-define=APP_VERSION=1.0.0
```

Without `SENTRY_DSN` only Supabase is used. `APP_VERSION` is optional and only
labels the report.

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
