import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../location_service.dart';

class _WebPermissionDenied implements Exception {}

class _WebPositionUnavailable implements Exception {}

class _WebPositionTimeout implements Exception {}

/// Uses the browser Geolocation API directly so the permission prompt is always
/// triggered by `navigator.geolocation.getCurrentPosition`, independent of how
/// the geolocator web plugin was registered.
Future<LocationResult> resolveWebLocation() async {
  try {
    if (!web.window.isSecureContext) {
      return const LocationResult(LocationStatus.insecureContext, null);
    }
  } catch (_) {
    return const LocationResult(LocationStatus.insecureContext, null);
  }

  // Inspect the existing permission first: if already denied, no prompt can
  // appear until the user changes site permissions in browser settings.
  try {
    final web.PermissionStatus status = await web.window.navigator.permissions
        .query(<String, String>{'name': 'geolocation'}.jsify() as JSObject)
        .toDart;
    if (status.state == 'denied') {
      return const LocationResult(LocationStatus.permissionDenied, null);
    }
  } catch (_) {
    // Permissions API unsupported; getCurrentPosition will prompt directly.
  }

  try {
    final web.Geolocation geolocation = web.window.navigator.geolocation;
    final web.GeolocationPosition position = await _getCurrentPosition(
      geolocation,
    ).timeout(const Duration(seconds: 20));
    final web.GeolocationCoordinates coords = position.coords;
    return LocationResult(
      LocationStatus.found,
      '${coords.latitude.toStringAsFixed(3)}, '
          '${coords.longitude.toStringAsFixed(3)}',
      lat: coords.latitude,
      lng: coords.longitude,
    );
  } on _WebPermissionDenied {
    return const LocationResult(LocationStatus.permissionDenied, null);
  } on _WebPositionTimeout {
    return const LocationResult(LocationStatus.timedOut, null);
  } on _WebPositionUnavailable {
    return const LocationResult(LocationStatus.failed, null);
  } catch (_) {
    return const LocationResult(LocationStatus.blockedByBrowser, null);
  }
}

Future<web.GeolocationPosition> _getCurrentPosition(
  web.Geolocation geolocation,
) {
  final Completer<web.GeolocationPosition> completer =
      Completer<web.GeolocationPosition>();

  geolocation.getCurrentPosition(
    ((web.GeolocationPosition position) {
      if (!completer.isCompleted) completer.complete(position);
    }).toJS,
    ((web.GeolocationPositionError error) {
      if (completer.isCompleted) return;
      switch (error.code) {
        case 1:
          completer.completeError(_WebPermissionDenied());
        case 3:
          completer.completeError(_WebPositionTimeout());
        default:
          completer.completeError(_WebPositionUnavailable());
      }
    }).toJS,
    web.PositionOptions(
      enableHighAccuracy: false,
      timeout: 15000,
      maximumAge: 0,
    ),
  );

  return completer.future;
}
