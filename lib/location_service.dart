import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import 'src/location_web_stub.dart'
    if (dart.library.html) 'src/location_web_impl.dart';

enum LocationStatus {
  found,
  permissionDenied,
  serviceDisabled,
  insecureContext,
  blockedByBrowser,
  timedOut,
  failed,
}

class LocationResult {
  const LocationResult(this.status, this.place, {this.lat, this.lng});

  final LocationStatus status;
  final String? place;

  /// Raw GPS coordinates when a fix was found — lets the map drop the
  /// real fix/dot instead of a design-mock position.
  final double? lat;
  final double? lng;
}

/// Prompts for location access, resolves the current fix and names the area.
Future<LocationResult> resolveCurrentLocation() async {
  if (kIsWeb) return resolveWebLocation();

  if (!await Geolocator.isLocationServiceEnabled()) {
    return const LocationResult(LocationStatus.serviceDisabled, null);
  }

  LocationPermission permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    return const LocationResult(LocationStatus.permissionDenied, null);
  }

  // Foreground access is granted. Ask once to escalate to "always"
  // (background) access so offers can stay fresh even when the app
  // isn't open — the OS decides the prompt (Android 11+ sends the
  // user to Settings; iOS shows the Always upgrade prompt). The
  // result is ignored: a while-in-use grant is enough to proceed.
  if (permission == LocationPermission.whileInUse) {
    try {
      await Geolocator.requestPermission();
    } catch (_) {
      // Desktop/unsupported platforms: foreground fix below still works.
    }
  }

  try {
    final Position position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: Duration(seconds: 15),
      ),
    );
    final String place = await _describePlace(position);
    return LocationResult(
      LocationStatus.found,
      place,
      lat: position.latitude,
      lng: position.longitude,
    );
  } on PermissionDeniedException {
    return const LocationResult(LocationStatus.permissionDenied, null);
  } catch (_) {
    return const LocationResult(LocationStatus.failed, null);
  }
}

/// Best estimated place name for a fix (most specific first). Returns
/// '' when reverse geocoding has no name — callers keep their previous
/// locality label instead of ever showing raw coordinates in the UI.
Future<String> _describePlace(Position position) async {
  try {
    final List<Placemark> placemarks = await Geocoding()
        .placemarkFromCoordinates(position.latitude, position.longitude);
    for (final Placemark mark in placemarks) {
      final String? name = _firstNonEmpty(<String?>[
        mark.subLocality,
        mark.locality,
        mark.subAdministrativeArea,
        mark.administrativeArea,
        mark.thoroughfare,
        mark.street,
        mark.name,
      ]);
      if (name != null) return name;
    }
  } catch (_) {
    // No place name available — empty is handled by callers.
  }
  return '';
}

String? _firstNonEmpty(List<String?> values) {
  for (final String? value in values) {
    if (value != null && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}
