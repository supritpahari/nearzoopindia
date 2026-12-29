# NearZoop web (React + Firebase) vs the Flutter app

This project imports the important files from `/mnt/Hard Drive/nearzoopweb`
into `ref/nearzoopweb/` and `assets/brand/`, then compares the logic of the
web screens with the logic already implemented in the Flutter app.

## Imported files

Brand / config (kept as reference, not compiled into the Flutter app):

- `assets/brand/nearzoop_logo.svg`, `assets/brand/app_icon.svg`,
  `assets/brand/apple-touch-icon.png`
- `ref/nearzoopweb/.env.example`, `ref/nearzoopweb/firebase.json`,
  `ref/nearzoopweb/firestore.rules`, `ref/nearzoopweb/storage.rules`,
  `ref/nearzoopweb/index.css`, `ref/nearzoopweb/README.md`,
  `ref/nearzoopweb/package.json`, `ref/nearzoopweb/.npmrc`,
  `ref/nearzoopweb/eslint.config.js`, `ref/nearzoopweb/tsconfig*.json`,
  `ref/nearzoopweb/index.html`, `ref/nearzoopweb/vercel.json`,
  `ref/nearzoopweb/.firebaserc`
- `ref/nearzoopweb/public/` — icon.svg, apple-touch-icon.png,
  firebase-messaging-sw.js, robots.txt, sitemap.xml
- `ref/nearzoopweb/src/firebase.ts`
- `ref/nearzoopweb/src/screens/*` — Splash, Onboarding, Locate,
  CustomerHome, CustomerMap, CustomerOffer, MyCoupons, CouponPass,
  TrendingNearby, Profile, ShopProfile, CustomerNotifications,
  RateReviewDialog, AuthFlow, SignInPhone, VerifyCode, EditProfile,
  Done, ErrorBoundary, ArtField, mapUtils, maskPhone, pinDom
- `ref/nearzoopweb/src/business/*` — geocode, feed, coupons, saved,
  follows, reviews, customer, customerName, offerLink, when, shop,
  redemptions, useSavedOffers, useCustomerName, mapResilience
- `ref/nearzoopweb/functions/` — index.js, emailTemplate.js, package.json
- `ref/nearzoopweb/api/` — email-otp.js, link-preview.js,
  notify-followers.js, rate-prompt.js, razorpay-order.js,
  razorpay-verify.js, razorpay-webhook.js

## Logic comparison by area

### Entry flow / routing (App.tsx, Splash.tsx)

Web:
- Splash holds 3–6 s (random), then `ask()`.
- `ask()` uses `navigator.geolocation.getCurrentPosition` with
  `{ timeout: 15000, enableHighAccuracy: false, maximumAge: 300000 }`.
- If the Permissions API says `denied`, the web falls back to the default
  fix (Gariahat, Kolkata) and continues.
- On success: caches coords, reverse-geocodes, shows `Location found: …`
  after ~900 ms and hands off after ~2300 ms.
- Routing in `App.tsx` `onProceed`: restored Firebase user → signed-in
  session → `go('home')`; else `hasOnboarded() && prefersGuest() &&
  cachedCoords()` → `go('home')`; else `go(hasOnboarded() ? 'auth' : 'onboard')`.
- Storage keys: `nz.onboarded`, `nz.guest`, `nz.coords`, `nz.radius`,
  `nz.locality`.

Flutter app (splash + onboarding):
- Shows `Finding your location...`, then `Location Found: <place>`; the
  spinner morphs into a tick; navigates to the onboarding pager; the
  onboarding's finish pushes the location selection screen.
- Missing: auth restore, onboarding flag (`nz.onboarded`), guest flag,
  cached coords/radius/locality reuse, deep-link routing, and the web's
  fallback-to-Gariahat behaviour when permission is already denied.

### Onboarding (Onboarding.tsx)

Web slides:
1. `Deals on your locality.` — "Live offers from shops around you …
   updated by the shops themselves." — sticker `20% OFF`
2. `Closer means better.` — "Share your location while using the app …
   Prefer not to? Pick a locality by hand — everything still works."
   — sticker `BOGO PLATES`
3. `Walk in. Show. Save.` — "Each offer says exactly how to redeem it …
   The shop's terms always apply." — sticker `10 FOR 8`

Web: dots jump pages; CTA `Next`, then `Find offers` on the last; `Skip`
in the header; both `finish()` and `Skip` set `nz.onboarded = 1` (try/catch)
and call `onExit()` (App routes to `auth`).

Flutter app: same three pages/headlines/bodies; `Next` then `Find offers`;
`Skip` triggers `onFinish`; `onFinish` pushes the location selection
screen. Missing: the `nz.onboarded` flag write and the routing to the auth
screen.

### Location setup (Locate.tsx, geocode.ts, mapUtils.ts)

Web constants: `ACCURACY_LIMIT = 500`, `MIN_KM = 0.5`, `MAX_KM = 10`,
slider `step={0.5}`; radius default 2 km (clamped 0.5–10).
Web behaviour:
- On mount, a quiet re-fix runs (`runFix(false)`); it never auto-advances.
- `runFix` uses `{ timeout: 12000, enableHighAccuracy: true, maximumAge: 0 }`.
- On success it caches coords and accuracy; if `accuracy > 500` it stays on
  the step with an honesty banner and bumps `fitKey`.
- Otherwise it resolves the locality name and, if `confirm`, calls
  `finish()`; `finish()` waits 850 ms before `onDone`.
- Retry link is labelled `Retry.`; primary button
  `Use my current location` / `Locating…`; secondary
  `Choose a locality manually`.
- Banner strings:
  - `Location is turned off for this site. Pick a locality to look around.`
  - `Couldn't get a fix right now. Try again or pick a locality.`
  - `Couldn't get an accurate fix (±X). Try again or pick a locality.`
- Manual locality picker: query must be ≥ 3 chars; 650 ms debounce; a
  module-level 1100 ms spacing guard; Nominatim search with `limit: 6`,
  `format: jsonv2`, `addressdetails: 1`; statuses
  `Searching…`, `Search failed — check your connection.`,
  `No matches. Try a nearby town or a PIN code.`; fine print
  `Place data © OpenStreetMap contributors.`
- Geocoding throttle: Nominatim min interval 1100 ms with coalescing
  (latest coords win); locality resolution picks
  `neighbourhood ?? suburb ?? quarter ?? city_district ?? village ??
  town ?? city`.
- Distance: `haversineKm` (R = 6371); `fmtKm` rounds to 0.5 km steps.

Flutter app (location selection screen):
- Has the map, a radius ring that follows the slider (0.5–10 km, 0.5 steps),
  a fix banner with `Retry.`, a permission sheet
  (Precise/Approximate, While using the app / Only this time /
  Don’t allow), a manual locality picker with simple filtering, and a
  confirm sheet. The design's offer pills were removed from the map.
- Missing: the 500 m accuracy limit and honesty banner, the quiet mount
  re-fix, the 12000 ms / high-accuracy / `maximumAge: 0` fix options,
  radius commit on pointer release, the debounce/1100 ms locality search
  spacing, and the exact web banner strings.

Map engine (ported from `src/screens/CustomerMap.tsx`):
- `lib/src/map_geojson.dart` ports `circleRing` (65-point ring),
  `circleData` (radius polygon) and `dotData` (user point) verbatim;
  GeoJSON coordinates stay `[lng, lat]`.
- `lib/src/map_style.dart` ports `maplibreUtils.ts`'s `nzMapStyle()`:
  fetches Positron once per session (5 s timeout, failures not cached),
  repaints it into the NearZoop palette (tan land `#ecdcba`, white roads,
  green parks, blue water, olive-on-cream labels), silences the
  highway-shield `ref_length` filters, and appends `nz-poi-label`
  (zoom 15+) and `nz-housenumber` (zoom 19+). Falls back to the minimal
  keyless style. `NearZoopMap` uses this painted style by default (tan
  backdrop while loading) and still accepts an explicit `styleUrl`.
- `lib/widgets/nearzoop_map.dart` adds the `nz-cust-radius` GeoJSON
  source (polygon) plus `nz-cust-dot`, then layers `nz-cust-radius-line`
  (red `#fb4b32`, width 3.5, dash [2.2, 1.6], round cap),
  `nz-cust-dot-halo` (blue `#3b7ff0`, radius 17, opacity 0.22) and
  `nz-cust-dot` (blue `#3b7ff0`, radius 8.5, white stroke) — the same
  style the web's NearZoop-painted Positron style defines.
- When `fix`/`radiusKm` change, the sources are refreshed via
  `setGeoJsonSource`; when the fix changes, the camera is re-framed
  around the radius circle (`animateCamera` + `newLatLngBounds`,
  64 px padding, 650 ms) like the web's `fitBounds`.
- `LocationResult` now carries the raw GPS `lat`/`lng`, so a successful
  location fetch sets the map's fix; the location screen passes
  `fix`/`radiusKm` to `NearZoopMap` and hides the design-mock ring and
  pulsing dot when `useRealMap` is true (the map layers draw them).
- Offer pin markers (DOM markers from `pinDom.ts`) are not ported;
  the design's offer pills were removed from the location map.

### Auth (AuthFlow.tsx, SignInPhone.tsx, VerifyCode.tsx)

Web:
- Phone step validates `/^\d{10}$/`; signs in with
  `signInWithPhoneNumber(auth, '+91' + phone, recaptcha)` using an
  invisible RecaptchaVerifier (`nz-recaptcha`).
- Code step: 6 boxes, auto-submit when all filled, paste fills forward,
  Backspace clears current/previous, arrow-key navigation, Enter submits,
  resend countdown 30 s.
- Google sign-in via popup; `maskPhone` formats `+91 12345 ••• 67`.
- `Skip` / `Not now` route to a guest flow; fine print about browsing
  without an account.

Flutter app: no auth screens. All of the above is missing.

### Data layer (feed, coupons, saved, follows, reviews, redemptions, customer)

Web (Firestore):
- `feed/{shopUid}_{offerId}` public mirror; written only for verified,
  non-lapsed shops and statuses live/scheduled/ended/paused; draft/review/
  changes offers get no mirror; holiday mode keeps the doc with
  `shopPaused: true`.
- Display state is derived from dates at read time; views counted in
  `shops/{uid}/views` (incremented on the offer doc).
- Coupons: doc id is the code; alphabet excludes 0/O/1/I;
  `NZ-XXXX-YYYY`; claim in a transaction, self-claim refused;
  state precedence `used > revoked > expired > valid`.
- Saved offers: `users/{uid}/savedOffers/{offerId}`; legacy
  `nz.saved` migration.
- Follows: `follows/{cid}/shops/{sid}` + `shops/{sid}/followers/{cid}`
  in one batch; notifications in `customerNotifications/{cid}/items`.
- Reviews: `shops/{uid}/reviews/{offerId}_{customerUid}`; average/count
  derived; one doc per (offer, customer).
- Redemptions: `redemptions` (customerUid == uid, newest first);
  `reportRedemption` writes `redemption_reports`.
- Customer profile: `users/{uid}` → `profile` map (name/phone/email,
  `phoneVerified`); legacy `customers/{uid}` fallback.
- Helpers: `fmtWhen` (`24 Oct, 10:30 AM`), `fmtDay`, `rel`, `fmtKm`,
  `haversineKm`, `requestFix`, `FALLBACK_FIX = { lat: 22.5186, lng: 88.3655 }`.

Flutter app: none of the Firestore data layer is implemented (no
firebase_* dependencies in pubspec.yaml).

### Shared utilities and copy differences

Web copy vs Flutter app copy:
- Web splash: `Finding your locality…`, footer `Location found: …`,
  fallback `Location unavailable — showing …`.
- Flutter splash: `Finding your location...`, `Location Found: <place>`.
- Web Locate primary/secondary labels differ from the Flutter location
  selection screen's own buttons.
- Web geocode locality/address formatting (street + locality + region +
  pin) is not ported; Flutter currently shows coordinates when reverse
  geocoding is unavailable.

## Summary

Imported: logo/icon assets, Firebase config sample, Firestore rules,
brand tokens, all web source screens/business modules and functions, kept
under `ref/nearzoopweb/` for reference.

Already matched by the Flutter app: design-matched splash (with tick morph
and location-found status), 3-page onboarding pager (Next/Find offers/
Skip/dots), interactive location selection (map ring, radius slider,
offer bubbles, fix banner, permission sheet, locality picker, confirm).

Not yet ported (web logic not implemented in the app): auth flow
(phone OTP, Google, guest), app routing/session restore, onboarding
persistence flag, Locate accuracy-limit/quiet-re-fix behaviour, exact
Locate banner strings and manual-search throttling, and the whole
Firestore data layer (feed mirror, coupons, saved offers, follows,
notifications, reviews, redemptions).
