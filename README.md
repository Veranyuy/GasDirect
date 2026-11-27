# GazDirect

Gas cylinder refill and household extras delivery for Buea and Limbe, Cameroon.
Flutter app backed by Supabase (project `yqbamwkshtofusdnsowy`, eu-central-1).

## Run

```sh
flutter pub get
flutter run -d chrome        # local preview (geolocator needs localhost/HTTPS)
flutter run -d <device>
```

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
