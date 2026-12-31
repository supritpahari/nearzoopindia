# nearzoopindia

A Flutter app for NearZoop — offers in your para, right now.

## What is implemented

- **Splash** (`lib/splash_screen.dart`): `Finding your location…`, location
  access request, `Location Found: <PLACE>` with the spinner→tick morph,
  then the onboarding.
- **Onboarding** (`lib/onboarding_screen.dart`): 3 pages with dots,
  `Skip`, `Next` / `Find offers`.
- **Location selection** (`lib/location_selection_screen.dart`): interactive
  map band, radius slider (0.5–10 km, 0.5 steps),
  permission sheet (Precise/Approximate, While using the app / Only this
  time / Don’t allow), manual locality picker, fix banner with `Retry.`,
  and a confirm sheet. The design's offer pills were removed from the map.
- **Real map** (`lib/widgets/nearzoop_map.dart` + `lib/src/map_geojson.dart` +
  `lib/src/map_style.dart`):
  MapLibre GL with the free OpenFreeMap Positron style repainted into the
  NearZoop palette (tan land, white roads, green parks, POI labels; ported
  from `src/business/maplibreUtils.ts`), the NearZoop overlays ported from
  the web engine (`src/screens/CustomerMap.tsx`):
  the dashed red search-radius circle (GeoJSON polygon), the blue user dot
  with halo, source/layer updates when the fix or radius changes, and a
  camera re-frame around the circle on fix change. The design-mock ring and
  pulsing dot are used only when `useRealMap: false` (widget tests).
- **Tap animations** app-wide via the shared `TapFeedback` widgets.
- **Firebase** (set up with the FlutterFire CLI, project `nearzoop`):
  `lib/firebase_options.dart`, `Firebase.initializeApp()` in `main()`,
  `firebase_core` / `firebase_auth` / `cloud_firestore` /
  `firebase_storage` / `firebase_analytics` packages, and a
  `lib/src/firebase.dart` service mirror of the web's `src/firebase.ts`.
- **Home screen** (`lib/home_screen.dart`) with the three-state bottom
  sheet (full-map peek / half list / full list), map offer pills as
  native markers, Explore categories grid, Saved tab, signed-in
  profile, offer detail with coupon claiming, and search
  (`lib/search_screen.dart`); static copy lives in
  `lib/home_screen_copy.dart` / `HOME_SCREEN_COPY.md`.

## Tests

`flutter test` (38 tests: splash, onboarding, location selection,
change location, sign-in/OTP, tap feedback, saved/home empty states).
`flutter analyze` is clean.

## Web vs app

See [WEB_VS_APP.md](WEB_VS_APP.md) for the comparison of the imported web
files (screens, business modules, Firebase config, rules, functions) with
the implemented Flutter logic.

## Code push (Shorebird) — patch updates without store updates

Dart-only fixes can be shipped OTA via [Shorebird](https://shorebird.dev):
users on a Shorebird-built release download the patch on next launch
(`lib/src/code_push.dart` triggers a background check; the native
updater also auto-checks). Native changes — new plugins, Android
manifest/Gradle, icons, permissions — still need a normal release.

One-time setup (needs your Shorebird account, ~5 minutes):

1. Create an account at https://shorebird.dev
2. Install the CLI and link the app (rewrites `app_id` in `shorebird.yaml`):
   `curl -sL https://shorebird.dev/install.sh | bash`, then
   `shorebird login && shorebird init`
3. Create an API token at shorebird.dev → Account → API tokens, and add
   it as the `SHOREBIRD_TOKEN` repo secret in GitHub.

After that CI does the rest: pushes to `main` build the release APK
with Shorebird, and when `lib/` changed the workflow automatically
publishes a patch for that release version. Locally you can publish
manually with `shorebird patch android`.
