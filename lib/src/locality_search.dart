import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// One Nominatim search hit for the manual locality picker — the locality's
/// own name ([primary], stored and shown big) plus the rest of the address
/// ([secondary]) for disambiguation. Ported from the web's `SearchHit`
/// (`src/screens/Locate.tsx`).
class LocalityHit {
  const LocalityHit({
    required this.lat,
    required this.lng,
    required this.primary,
    required this.secondary,
  });

  final double lat;
  final double lng;
  final String primary;
  final String secondary;
}

/// Injectable so widget tests can substitute a fake instead of hitting
/// Nominatim over the network.
typedef LocalitySearcher = Future<List<LocalityHit>> Function(String query);

DateTime? _lastSearchAt;

/// Nominatim forward search for the manual locality picker — same
/// one-call-per-second discipline as the web (`searchLocalities` in
/// `Locate.tsx`): at most ~1 request per 1100 ms, `limit: 6`,
/// `format: jsonv2`, `addressdetails: 1`. Throws on HTTP failure so the
/// picker can show its "Search failed" state.
Future<List<LocalityHit>> searchLocalities(String query) async {
  final DateTime? last = _lastSearchAt;
  if (last != null) {
    final Duration wait =
        const Duration(milliseconds: 1100) - DateTime.now().difference(last);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
  }
  _lastSearchAt = DateTime.now();

  final Uri uri = Uri.https(
    'nominatim.openstreetmap.org',
    '/search',
    <String, String>{
      'format': 'jsonv2',
      'q': query,
      'limit': '6',
      'addressdetails': '1',
      'accept-language': 'en',
    },
  );
  final http.Response res = await http
      .get(
        uri,
        headers: <String, String>{
          // Nominatim's usage policy requires a descriptive UA.
          'User-Agent': 'NearZoopApp/1.0 (Flutter; NearZoop)',
        },
      )
      .timeout(const Duration(seconds: 5));
  if (res.statusCode != 200) throw StateError('${res.statusCode}');
  final dynamic decoded = jsonDecode(res.body);
  if (decoded is! List) throw StateError('bad response');
  return decoded.map((dynamic item) {
    final Map<String, dynamic> m = item as Map<String, dynamic>;
    final String display = (m['display_name'] as String?) ?? '';
    final String name = (m['name'] as String?)?.trim() ?? '';
    final String primary = name.isNotEmpty
        ? name
        : display.split(',').first.trim();
    final String secondary = display.split(',').skip(1).join(',').trim();
    return LocalityHit(
      lat: double.tryParse('${m['lat']}') ?? 0,
      lng: double.tryParse('${m['lon']}') ?? 0,
      primary: primary,
      secondary: secondary,
    );
  }).toList();
}
