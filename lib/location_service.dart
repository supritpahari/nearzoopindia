import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import 'src/location_web_stub.dart' if (dart.library.html) 'src/location_web_impl.dart';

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

Future<String> _describePlace(Position position) async {
  try {
    final List<Placemark> placemarks = await Geocoding()
        .placemarkFromCoordinates(position.latitude, position.longitude);
    for (final Placemark mark in placemarks) {
      final String? name = _firstNonEmpty(<String?>[
        mark.locality,
        mark.subLocality,
        mark.subAdministrativeArea,
        mark.administrativeArea,
        mark.name,
      ]);
      if (name != null) return name;
    }
  } catch (_) {
    // Fall back to coordinates when reverse geocoding isn't available.
  }
  return _formatCoordinates(position);
}

String _formatCoordinates(Position position) =>
    '${position.latitude.toStringAsFixed(3)}, '
    '${position.longitude.toStringAsFixed(3)}';

String? _firstNonEmpty(List<String?> values) {
  for (final String? value in values) {
    if (value != null && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}
