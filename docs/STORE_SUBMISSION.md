# Store submission pack — GazDirect 1.0.0 (build 2)

Everything the founder needs to put GazDirect on Google Play and the App Store,
in the order it has to happen. The repository side is done; the items at the
bottom are the manual steps only a person with the store accounts can do.

- Package / bundle id: `com.gazdirect.gazdirect`
- Release version: `1.0.0+2` (`version:` in `pubspec.yaml`; Flutter turns the
  `+2` into Android `versionCode` and iOS `CFBundleVersion`)
- Privacy policy: <https://veranyuy.github.io/GasDirect/privacy.html>
- Terms: <https://veranyuy.github.io/GasDirect/terms.html>
- Cancellation / refunds: <https://veranyuy.github.io/GasDirect/cancellation.html>

---

## 1. Versioning

`pubspec.yaml` is the single source of truth:

```yaml
version: 1.0.0+2
```

Bump the number before every store upload (`1.0.0+3`, …). Google Play rejects a
reused `versionCode`; the App Store rejects a reused build number for the same
version.

---

## 2. Android signing

`android/app/build.gradle.kts` reads `android/key.properties` when it exists and
uses the release signing config; when the file is missing it falls back to the
debug key, so local and CI builds never break. `android/key.properties`,
`*.jks` and `*.keystore` are git-ignored.

### 2.1 Create the upload keystore (once)

Run from the repository root so the file lands where the Gradle config looks
for it (`storeFile` is relative to `android/app`):

```bash
keytool -genkey -v \
  -keystore android/app/upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

Use a strong password and store the `.jks` and its passwords in a password
manager plus an offline backup. Losing this key means the app can never be
updated on Play under the same listing (unless Play App Signing key reset is
approved).

### 2.2 Fill in the properties file

```bash
cp android/key.properties.example android/key.properties
```

```properties
storePassword=********
keyPassword=********
keyAlias=upload
storeFile=upload-keystore.jks
```

`storeFile` is relative to `android/app`, so the properties above point at
`android/app/upload-keystore.jks`, exactly where the `keytool` command creates
it. The same command is repeated in `android/key.properties.example`.

### 2.3 Build the signed release AAB

Replace the support values with the real launch numbers, then run:

```bash
flutter build appbundle --release \
  --dart-define=SUPPORT_PHONE="+237 6 XX XX XX XX" \
  --dart-define=SUPPORT_WHATSAPP=2376XXXXXXXX \
  --dart-define=SUPPORT_EMAIL=support@gazdirect.cm \
  --dart-define=ENABLE_MOBILE_MONEY=false \
  --dart-define=SENTRY_DSN="https://<key>@<org>.ingest.sentry.io/<project>"
```

- `SUPPORT_WHATSAPP` is digits only, international form, no `+` or spaces
  (`2376XXXXXXXX`); a nine-digit Cameroon number is also accepted and gets
  `237` added.
- `SENTRY_DSN` is optional — omit it to keep crash reports only in
  `app_error_logs`.
- `ENABLE_MOBILE_MONEY=false` at launch; flip it once the mobile-money
  integration is live.
- Output: `build/app/outputs/bundle/release/app-release.aab`.

To verify locally that the release build is signed with the upload key (not the
debug key):

```bash
jarsigner -verify -verbose -certs \
  build/app/outputs/bundle/release/app-release.aab | head
```

### 2.4 iOS signing

Open `ios/Runner.xcworkspace` in Xcode, select the Runner target:

1. Team: the GazDirect Apple Developer team; bundle id
   `com.gazdirect.gazdirect`; enable **Push Notifications** and
   **Background Modes → Location updates** and **Remote notifications**.
2. Signing: automatic signing with an App Store distribution profile.
3. `Info.plist` already declares the location and photo-library usage strings;
   keep the French and English wording.
4. Build:

```bash
flutter build ipa --release \
  --dart-define=SUPPORT_PHONE="+237 6 XX XX XX XX" \
  --dart-define=SUPPORT_WHATSAPP=2376XXXXXXXX \
  --dart-define=SUPPORT_EMAIL=support@gazdirect.cm \
  --dart-define=SENTRY_DSN="https://<key>@<org>.ingest.sentry.io/<project>"
```

5. Upload with Xcode Organizer or `xcrun altool`, answer **export compliance**
   (the app uses only standard HTTPS/TLS encryption, no proprietary crypto),
   then distribute through TestFlight before review.

---

## 3. Google Play listing copy

### English (default)

**App name:** GazDirect

**Short description (≤80):**
Order gas cylinder refills from verified depots near you in Cameroon.

**Full description:**

```
GazDirect brings the gas depot to your door.

Order a refill or a new cylinder from a verified local depot in Buea, Limbe,
Douala or Yaoundé, drop a pin for your delivery address, and follow your rider
from pickup to your gate.

WHY GAZDIRECT
• Verified depots — every depot is reviewed before it can sell on the platform.
• Clear prices — the cylinder, the delivery fee and the total are shown before
  you confirm. No surprise charges.
• Live tracking — see when your order is accepted, picked up and on the way.
• Cash on delivery — pay the rider when the gas arrives. Mobile money will be
  added as a payment option.
• Real support — report a late, wrong or damaged order in two taps and our team
  follows it up with the depot.

HOW IT WORKS
1. Choose your city and a nearby depot.
2. Pick a cylinder refill or an accessory and set your delivery pin.
3. Confirm the order and wait for the depot to accept it.
4. Follow the rider and pay cash on delivery.

FOR DEPOTS AND RIDERS
Depot owners get a workspace for their catalogue, delivery zones, riders and
daily cash reconciliation. Riders get a simple delivery list with route
tracking. Depot and rider accounts are approved by the GazDirect team.

Questions? Reach us from the Support screen in the app, or write to
support@gazdirect.cm.

Privacy policy: https://veranyuy.github.io/GasDirect/privacy.html
Terms of service: https://veranyuy.github.io/GasDirect/terms.html
```

### French

**Nom de l’application :** GazDirect

**Description courte (≤80) :**
Commandez vos recharges de gaz auprès de dépôts vérifiés au Cameroun.

**Description complète :**

```
GazDirect amène le dépôt de gaz jusqu’à votre porte.

Commandez une recharge ou une nouvelle bouteille auprès d’un dépôt vérifié à
Buea, Limbe, Douala ou Yaoundé, placez votre point de livraison et suivez votre
livreur du ramassage jusqu’à votre portail.

POURQUOI GAZDIRECT
• Dépôts vérifiés — chaque dépôt est contrôlé avant de vendre sur la plateforme.
• Prix clairs — la bouteille, les frais de livraison et le total sont affichés
  avant la confirmation. Pas de frais surprises.
• Suivi en direct — voyez quand la commande est acceptée, ramassée et en route.
• Paiement à la livraison — payez le livreur en espèces à la réception. Le
  mobile money sera ajouté comme moyen de paiement.
• Un vrai support — signalez une commande en retard, erronée ou endommagée en
  deux gestes ; notre équipe fait le suivi avec le dépôt.

COMMENT ÇA MARCHE
1. Choisissez votre ville et un dépôt proche.
2. Sélectionnez une recharge ou un accessoire et placez votre point de
   livraison.
3. Confirmez la commande et attendez que le dépôt l’accepte.
4. Suivez le livreur et payez à la livraison.

POUR LES DÉPÔTS ET LES LIVREURS
Les gérants de dépôt disposent d’un espace pour leur catalogue, leurs zones de
livraison, leurs livreurs et leur caisse quotidienne. Les livreurs reçoivent une
liste de livraisons simple avec le suivi d’itinéraire. Les comptes dépôt et
livreur sont approuvés par l’équipe GazDirect.

Une question ? Écrivez-nous depuis l’écran Support de l’application ou à
support@gazdirect.cm.

Politique de confidentialité :
https://veranyuy.github.io/GasDirect/privacy.html
Conditions d’utilisation :
https://veranyuy.github.io/GasDirect/terms.html
```

### Play Console details

| Field | Value |
| --- | --- |
| Category | Business / Shopping (choose **Shopping**) |
| Tags | Gas delivery, Home services |
| Contact email | support@gazdirect.cm |
| Website | https://veranyuy.github.io/GasDirect/ |
| Privacy policy | https://veranyuy.github.io/GasDirect/privacy.html |
| Ads | No ads |
| In-app purchases | No |
| Content rating | Everyone / PEGI 3 — no violence, gambling, user-generated content or unrestricted social features |
| Target audience | 18+ (financial transactions, delivery) |
| Data deletion | In-app **Profile → Delete account**; also by email to support@gazdirect.cm |

---

## 4. Apple App Store listing

| Field | English | French |
| --- | --- | --- |
| Name (≤30) | GazDirect | GazDirect |
| Subtitle (≤30) | Gas refills, delivered | Recharges de gaz livrées |
| Category | Shopping | Achats |
| Keywords (≤100) | gas,cylinder,refill,cooking gas,delivery,Cameroon,Buea,Limbe,Douala,Yaounde | gaz,bouteille,recharge,cuisine,livraison,Cameroun,Buea,Limbe,Douala,Yaoundé |
| Support URL | https://veranyuy.github.io/GasDirect/ | same |
| Marketing URL | https://veranyuy.github.io/GasDirect/ | same |
| Privacy policy | https://veranyuy.github.io/GasDirect/privacy.html | same |

Use the same full description as the Play listing above. Apple review notes:
see section 6.

---

## 5. Data Safety / App Privacy answers

GazDirect collects only what an order, a delivery and crash diagnostics need.
It does **not** show ads, sell data or use third-party advertising trackers.

| Data type | Collected | Shared | Purpose / notes |
| --- | --- | --- | --- |
| Approximate location | Yes | With the depot and rider fulfilling the order | Choosing the delivery area |
| Precise location | Yes | With the depot and rider fulfilling the order | Delivery pin; rider live tracking only while on shift with an active delivery, shown with a persistent notification |
| Name | Yes | With the depot and rider for the order | Account, delivery hand-off |
| Phone number | Yes | With the depot and rider for the order | Order contact, support |
| Email address | Yes (account users) | No | Sign-in, receipts, account recovery |
| Order history | Yes | With the depot fulfilling the order | Order management, support, cash reconciliation |
| Photos | Optional | With the depot’s customers | Depot logo and rider/depot profile photos chosen by the user |
| Crash logs / diagnostics | Yes | No | `app_error_logs` and optional Sentry; sanitized of phone/email/token values |
| Device or other IDs | Yes (FCM token) | No | Push notifications for order updates |
| Payment info | No card data | — | Cash on delivery only at launch; mobile money is disabled |

Global answers:

- Data encrypted in transit: **Yes** (HTTPS/TLS; Supabase Row Level Security
  enforces per-user access).
- Users can request data deletion: **Yes** — in-app account deletion and
  support@gazdirect.cm.
- Data sold to third parties: **No**.
- Data used for tracking across apps/sites: **No**.
- Committed to Play Families policy: **No** (not directed at children).

Background location justification for the Play Console (rider workspace only):

> GazDirect uses background location only when a rider starts a shift and has an
> active delivery. The location keeps the customer’s live tracking and the
> depot’s dispatch view accurate while the app is in the background, and stops
> when the delivery is completed or the rider ends the shift. Customers never
> share background location.

---

## 6. Reviewer demo notes and credentials

Reviewers can complete the customer journey without an account: guest checkout
is enabled, so no sign-in is needed to browse depots, order and pay cash on
delivery.

Create the reviewer accounts in the Supabase dashboard before submitting (keep
the passwords in the Play Console / App Store Connect review notes, never in
this repository):

| Role | Email | Notes |
| --- | --- | --- |
| Customer (optional) | `reviewer.customer@gazdirect.cm` | Email/password account; guest checkout also works |
| Depot owner | `reviewer.depot@gazdirect.cm` | `distributors.owner_user_id` = this user, `approval_status = 'approved'`, Buea |
| Rider | `reviewer.rider@gazdirect.cm` | `riders.user_id` = this user, approved, `uses_app = true`, linked to the demo depot |

Reviewer script:

1. Open the app, allow notifications (optional), choose **Buea**.
2. Pick the demo depot, add a 12.5 kg refill, set the delivery pin and place the
   order as a guest. The order appears as **Confirming**.
3. Sign in as the depot owner to accept the order; as the rider, accept the
   delivery and advance pickup → en route → delivered.
4. Back as the customer, open the order, submit a rating and open a support
   ticket (Support → order problem).
5. Depot workspace: catalogue, zones, riders, cash day. Rider workspace:
   available deliveries and live tracking.

Notes for the reviewer:

- The dispatch console is PIN-gated and is an internal operations tool; it is
  not needed for review. The PIN is configured server-side and is not shipped in
  the app.
- Cash on delivery is the only payment method in this build; mobile money is
  intentionally disabled.
- Background location is requested only in the rider workspace when a shift
  starts.

---

## 7. Screenshots and store assets

Prepare per language (EN/FR) and per required size:

- Phone: 1080×1920 or 1440×2560 (Play), 6.7" and 6.5" (App Store).
- Customer: home/depot list, order tracking map, delivered + rating, support.
- Depot: dashboard with incoming order.
- Rider: delivery list with live route.
- Feature graphic 1024×500 (Play), app icon 512×512 (Play) and 1024×1024
  (App Store).

Do not show real customer phone numbers or addresses in screenshots; use the
demo fixtures.

---

## 8. Pre-submission verification

Run these before every upload:

```bash
flutter analyze
flutter test

# Live backend lifecycle + RLS check; the script rolls back and leaves no rows.
psql "$SUPABASE_DB_URL" -f supabase/tests/staging_e2e_check.sql
```

The staging check covers depot profile/photo metadata, item and zone pricing, a
guest order priced by the server, depot accept, dispatch rider assignment,
pickup → en route → arrived → delivered, cash settlement and handover,
`rider_cash_day()`, the customer review and a support ticket, plus guest-to-guest
and depot-to-depot isolation.

Then, on a real phone with the release build:

- [ ] Place a cash order and watch it move through every status.
- [ ] Tap the support call, WhatsApp and email buttons — they reach the real
      launch contacts.
- [ ] Sign in as depot owner, accept an order, check the cash day.
- [ ] Sign in as a rider, start a shift, verify the tracking notification.
- [ ] Delete a test account from Profile.

---

## 9. Manual founder steps (not in the repository)

1. **Real support contacts** — decide the launch phone, WhatsApp and email, then
   pass them as `--dart-define` at build time (and keep
   `lib/config/support_config.dart` defaults in sync for web builds).
2. **Firebase** — add `android/app/google-services.json` and the iOS
   `GoogleService-Info.plist`, then set the `FIREBASE_SERVICE_ACCOUNT` secret for
   the `send-push-notification` edge function and deploy it.
3. **Release keystore** — generate the upload keystore and fill
   `android/key.properties` locally; upload the AAB to Play, enable Play App
   Signing, and keep an offline backup of the key.
4. **Live click-through** — install the signed build on a real phone, run the
   checklist in section 8, and only then submit for review.
