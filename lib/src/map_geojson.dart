import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

/// Port of the web's GeoJSON helpers from `src/screens/CustomerMap.tsx`
/// (NZ_RING constant + `circleData`/`dotData`). Coordinates follow the
/// GeoJSON/MapLibre order `[lng, lat]`.

/// A 65-point ring approximating a `km`-radius circle around the fix —
/// flat-earth degrees are plenty accurate at ≤10 km.
List<List<double>> circleRing(LatLng center, double km) {
  final double dLat = km / 111.32;
  final double dLng =
      km / (111.32 * math.max(math.cos(center.latitude * math.pi / 180), 0.01));
  final List<List<double>> ring = <List<double>>[];
  for (int i = 0; i <= 64; i++) {
    final double angle = (i / 64) * math.pi * 2;
    ring.add(<double>[
      center.longitude + dLng * math.cos(angle),
      center.latitude + dLat * math.sin(angle),
    ]);
  }
  return ring;
}

/// The radius polygon (a closed ring counts as a polygon) as a GeoJSON
/// FeatureCollection, or an empty collection when there is no fix.
Map<String, dynamic> circleData(LatLng? center, double km) {
  if (center == null) {
    return <String, dynamic>{'type': 'FeatureCollection', 'features': <dynamic>[]};
  }
  return <String, dynamic>{
    'type': 'FeatureCollection',
    'features': <dynamic>[
      <String, dynamic>{
        'type': 'Feature',
        'id': 'nz-cust-radius',
        'properties': <String, dynamic>{},
        'geometry': <String, dynamic>{
          'type': 'Polygon',
          'coordinates': <dynamic>[circleRing(center, km)],
        },
      },
    ],
  };
}

/// The user dot (a single Point feature) as a GeoJSON FeatureCollection.
Map<String, dynamic> dotData(LatLng? center) {
  if (center == null) {
    return <String, dynamic>{'type': 'FeatureCollection', 'features': <dynamic>[]};
  }
  return <String, dynamic>{
    'type': 'FeatureCollection',
    'features': <dynamic>[
      <String, dynamic>{
        'type': 'Feature',
        'id': 'nz-cust-dot',
        'properties': <String, dynamic>{},
        'geometry': <String, dynamic>{
          'type': 'Point',
          'coordinates': <double>[
            center.longitude,
            center.latitude,
          ],
        },
      },
    ],
  };
}
