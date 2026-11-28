# GazDirect

Gas cylinder refill and household extras delivery for Buea and Limbe, Cameroon.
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

## Android release signing

1. Create the upload keystore (see `android/key.properties.example`).
2. Copy `android/key.properties.example` to `android/key.properties` and fill it.
3. `flutter build appbundle --release`

`android/key.properties`, `*.jks` and `*.keystore` are git-ignored. Without the
properties file Gradle falls back to debug signing, which is fine for local
release runs but not for Play.

## Backend

`supabase/migrations/` contains a reproducible baseline and the remote
migration history; `supabase/functions/` contains the three Edge Functions,
including the ApyHub profile-photo cutout. See `supabase/README.md` for
deployment, secrets and dispatch PIN rotation.
