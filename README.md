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
- **Home screen copy** (`lib/home_screen_copy.dart`, `HOME_SCREEN_COPY.md`).
  The full home screen widget is still to be ported (web
  `src/screens/CustomerHome.tsx` is ~1260 lines and spans several screens:
  map-first canvas, location chip, Nearby/Explore/Saved/You tabs, sheets,
  offer detail, coupons, notifications, profile).

## Tests

`flutter test` (20 tests: splash, onboarding, location selection, tap
feedback, map GeoJSON builders, map style palette). `flutter analyze` is clean.

## Web vs app

See [WEB_VS_APP.md](WEB_VS_APP.md) for the comparison of the imported web
files (screens, business modules, Firebase config, rules, functions) with
the implemented Flutter logic.
