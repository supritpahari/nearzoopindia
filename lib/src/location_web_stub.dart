import '../location_service.dart';

/// Native builds never call this; the web implementation is selected via
/// conditional import when `dart.library.html` is available.
Future<LocationResult> resolveWebLocation() async =>
    const LocationResult(LocationStatus.failed, null);
