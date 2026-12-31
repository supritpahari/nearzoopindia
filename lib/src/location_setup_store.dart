import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted first-run location setup ("Where should we look for
/// offers?"). That screen shows only on the very first opening;
/// afterwards Splash reads this back and goes straight to Home.
const String kLocationSetupDoneKey = 'nz.location_setup_done';
const String kSavedLocalityKey = 'nz.locality';
const String kSavedRadiusKmKey = 'nz.radius_km';
const String kSavedFixLatKey = 'nz.fix_lat';
const String kSavedFixLngKey = 'nz.fix_lng';

class SavedLocationSetup {
  const SavedLocationSetup({
    required this.locality,
    required this.radiusKm,
    this.fix,
  });

  final String locality;
  final double radiusKm;
  final LatLng? fix;
}

/// The saved setup, or null when setup has never been completed.
Future<SavedLocationSetup?> loadSavedLocationSetup() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(kLocationSetupDoneKey) ?? false)) return null;
    final double? lat = prefs.getDouble(kSavedFixLatKey);
    final double? lng = prefs.getDouble(kSavedFixLngKey);
    return SavedLocationSetup(
      locality: prefs.getString(kSavedLocalityKey) ?? '',
      radiusKm: prefs.getDouble(kSavedRadiusKmKey) ?? 2.0,
      fix: (lat != null && lng != null) ? LatLng(lat, lng) : null,
    );
  } catch (_) {
    return null;
  }
}

/// Records a completed setup so later launches skip the screen.
Future<void> saveLocationSetup({
  required String locality,
  required double radiusKm,
  LatLng? fix,
}) async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kLocationSetupDoneKey, true);
    await prefs.setString(kSavedLocalityKey, locality);
    await prefs.setDouble(kSavedRadiusKmKey, radiusKm);
    if (fix != null) {
      await prefs.setDouble(kSavedFixLatKey, fix.latitude);
      await prefs.setDouble(kSavedFixLngKey, fix.longitude);
    }
  } catch (_) {
    // No persistence available (e.g. tests without the plugin) — the
    // setup screen will simply show again next launch.
  }
}
