import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;

/// Port of the web's `src/business/maplibreUtils.ts`: fetch the Positron base
/// style once, repaint it into the NearZoop palette (tan land, white roads,
/// soft green parks, blue water) and add the layers Positron leaves out
/// (named POI labels from zoom 15, house numbers from zoom 19). Falls back
/// to a bare-bones keyless style when the fetch fails — the map still works,
/// only the looks degrade.

const String kPositronStyleUrl = 'https://tiles.openfreemap.org/styles/positron';

/// The design's map palette (same values as the mockup artwork).
const String kNzLand = '#ecdcba';
const String _land = kNzLand;
const String _landSoft = '#e4d2ac';
const String _building = '#e2cfa6';
const String _buildingLine = '#c9b184';
const String _green = '#d4eac2';
const String _greenDeep = '#c8e2b2';
const String _water = '#a9d3ee';
const String _road = '#ffffff';
const String _roadCase = '#d9c49b';
const String _path = '#f7f1dc';
const String _rail = '#cdbd93';
const String _railDash = '#f7f1dc';
const String _boundary = '#b3a37e';
const String _label = '#7c6b4d';
const String _labelHalo = '#fff8e6';
const String _roadLabel = '#8a7a5b';
const String _waterLabel = '#4f7fa8';

/// Backdrop colour while the painted style loads / for the loading frame.
const Color kNzMapBackdrop = Color(0xFFECDCBA);

/// Paint overrides keyed by Positron's exact layer ids — merged into each
/// layer's existing paint so widths, opacities and zoom curves survive.
const Map<String, Map<String, dynamic>> _paint =
    <String, Map<String, dynamic>>{
  'background': <String, dynamic>{'background-color': _land},
  'park': <String, dynamic>{'fill-color': _green},
  'water': <String, dynamic>{'fill-color': _water},
  'landcover_wood': <String, dynamic>{'fill-color': _greenDeep},
  'landuse_residential': <String, dynamic>{'fill-color': _landSoft},
  'building': <String, dynamic>{
    'fill-color': _building,
    'fill-outline-color': _buildingLine,
  },
  'waterway': <String, dynamic>{'line-color': _water},
  'aeroway-area': <String, dynamic>{'fill-color': _road},
  'aeroway-runway': <String, dynamic>{'line-color': _road},
  'aeroway-runway-casing': <String, dynamic>{'line-color': _roadCase},
  'aeroway-taxiway': <String, dynamic>{'line-color': _road},
  'road_area_pier': <String, dynamic>{'fill-color': _road},
  'road_pier': <String, dynamic>{'line-color': _road},
  'highway_path': <String, dynamic>{'line-color': _path},
  'highway_minor': <String, dynamic>{'line-color': _road},
  'highway_major_casing': <String, dynamic>{'line-color': _roadCase},
  'highway_major_inner': <String, dynamic>{'line-color': _road},
  'highway_major_subtle': <String, dynamic>{'line-color': _roadCase},
  'highway_motorway_casing': <String, dynamic>{'line-color': _roadCase},
  'highway_motorway_inner': <String, dynamic>{'line-color': _road},
  'highway_motorway_subtle': <String, dynamic>{'line-color': _roadCase},
  'highway_motorway_bridge_casing': <String, dynamic>{'line-color': _roadCase},
  'highway_motorway_bridge_inner': <String, dynamic>{'line-color': _road},
  'railway': <String, dynamic>{'line-color': _rail},
  'railway_dashline': <String, dynamic>{'line-color': _railDash},
  'railway_service': <String, dynamic>{'line-color': _rail},
  'railway_service_dashline': <String, dynamic>{'line-color': _railDash},
  'railway_transit': <String, dynamic>{'line-color': _rail},
  'railway_transit_dashline': <String, dynamic>{'line-color': _railDash},
  'boundary_2': <String, dynamic>{'line-color': _boundary},
  'boundary_3': <String, dynamic>{'line-color': _boundary},
  'boundary_disputed': <String, dynamic>{'line-color': _boundary},
  'waterway_line_label': <String, dynamic>{
    'text-color': _waterLabel,
    'text-halo-color': _labelHalo,
  },
  'water_name_point_label': <String, dynamic>{
    'text-color': _waterLabel,
    'text-halo-color': _labelHalo,
  },
  'water_name_line_label': <String, dynamic>{
    'text-color': _waterLabel,
    'text-halo-color': _labelHalo,
  },
  'highway-name-path': <String, dynamic>{
    'text-color': _roadLabel,
    'text-halo-color': _labelHalo,
  },
  'highway-name-minor': <String, dynamic>{
    'text-color': _roadLabel,
    'text-halo-color': _labelHalo,
  },
  'highway-name-major': <String, dynamic>{
    'text-color': _roadLabel,
    'text-halo-color': _labelHalo,
  },
  'airport': <String, dynamic>{
    'text-color': _roadLabel,
    'text-halo-color': _labelHalo,
  },
  'label_other': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
  'label_village': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
  'label_town': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
  'label_state': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
  'label_city': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
  'label_city_capital': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
  'label_country_1': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
  'label_country_2': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
  'label_country_3': <String, dynamic>{
    'text-color': _label,
    'text-halo-color': _labelHalo,
  },
};

/// Positron's highway-shield filters compare `["<=", ["get", "ref_length"], 6]`
/// against tiles where `ref_length` is absent, which MapLibre reports as a
/// type warning on every mount. Coalescing the missing value to a sentinel
/// above the threshold keeps the intended behaviour and silences it.
const Set<String> _shieldLayers = <String>{
  'highway-shield-non-us',
  'highway-shield-us-interstate',
  'road_shield_us',
};

bool _isRefLengthGet(dynamic clause) {
  return clause is List &&
      clause.length >= 2 &&
      clause[0] == 'get' &&
      clause[1] == 'ref_length';
}

/// Merges the palette into the fetched style. Unknown layers keep their
/// original paint — only the ids above are touched.
Map<String, dynamic> _repaint(Map<String, dynamic> style) {
  final Object? layers = style['layers'];
  if (layers is! List) return style;
  for (final Object? layer in layers) {
    if (layer is! Map<String, dynamic>) continue;
    final Map<String, dynamic>? patch = _paint[layer['id']];
    if (patch == null) continue;
    final Object? existing = layer['paint'];
    layer['paint'] = <String, dynamic>{
      if (existing is Map) ...existing.cast<String, dynamic>(),
      ...patch,
    };
  }
  return style;
}

Map<String, dynamic> _quietShieldFilters(Map<String, dynamic> style) {
  final Object? layers = style['layers'];
  if (layers is! List) return style;
  for (final Object? layer in layers) {
    if (layer is! Map<String, dynamic>) continue;
    if (!_shieldLayers.contains(layer['id'])) continue;
    final Object? filter = layer['filter'];
    if (filter is! List) continue;
    layer['filter'] = filter.map((dynamic clause) {
      if (clause is List &&
          clause.length == 3 &&
          clause[0] == '<=' &&
          _isRefLengthGet(clause[1])) {
        return <dynamic>[
          '<=',
          <dynamic>['coalesce', <dynamic>['get', 'ref_length'], 99],
          clause[2],
        ];
      }
      return clause;
    }).toList();
  }
  return style;
}

/// Named point-of-interest label layer — shops, eateries, services, ATMs.
/// Positron ships no POI layers at all, but the vector tiles carry them;
/// this draws every named POI text-only in the design's olive-on-cream
/// label style, from zoom 15 so offer previews get shop names too.
Map<String, dynamic> _poiLabelLayer() {
  return <String, dynamic>{
    'id': 'nz-poi-label',
    'type': 'symbol',
    'source': 'openmaptiles',
    'source-layer': 'poi',
    'minzoom': 15,
    'filter': <dynamic>['has', 'name'],
    'layout': <String, dynamic>{
      'text-field': <dynamic>['get', 'name'],
      'text-font': <dynamic>['Noto Sans Regular'],
      'text-size': <dynamic>[
        'interpolate',
        <dynamic>['linear'],
        <dynamic>['zoom'],
        15,
        10,
        19,
        14,
      ],
      'text-max-width': 9,
      'text-letter-spacing': 0.05,
      'text-padding': 2,
      'symbol-sort-key': <dynamic>[
        'coalesce',
        <dynamic>['get', 'rank'],
        100,
      ],
    },
    'paint': <String, dynamic>{
      'text-color': _label,
      'text-halo-color': _labelHalo,
      'text-halo-width': 1.2,
    },
  };
}

/// House numbers on building footprints — appears when zoomed in close.
Map<String, dynamic> _housenumberLayer() {
  return <String, dynamic>{
    'id': 'nz-housenumber',
    'type': 'symbol',
    'source': 'openmaptiles',
    'source-layer': 'housenumber',
    'minzoom': 19,
    'layout': <String, dynamic>{
      'text-field': <dynamic>['get', 'housenumber'],
      'text-font': <dynamic>['Noto Sans Regular'],
      'text-size': 10,
    },
    'paint': <String, dynamic>{
      'text-color': _label,
      'text-halo-color': _labelHalo,
      'text-halo-width': 1,
    },
  };
}

/// Appends the layers Positron leaves out, on top of everything it draws.
Map<String, dynamic> _enrich(Map<String, dynamic> style) {
  final Object? layers = style['layers'];
  if (layers is List) {
    layers.add(_poiLabelLayer());
    layers.add(_housenumberLayer());
  }
  return style;
}

/// Bare-bones keyless style if the Positron fetch fails — tan land and blue
/// water, no labels. The map still works; only the looks degrade.
Map<String, dynamic> _minimalStyle() {
  return <String, dynamic>{
    'version': 8,
    'sources': <String, dynamic>{
      'openmaptiles': <String, dynamic>{
        'type': 'vector',
        'url': 'https://tiles.openfreemap.org/planet',
      },
    },
    'glyphs': 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
    'layers': <dynamic>[
      <String, dynamic>{
        'id': 'background',
        'type': 'background',
        'paint': <String, dynamic>{'background-color': _land},
      },
      <String, dynamic>{
        'id': 'water',
        'type': 'fill',
        'source': 'openmaptiles',
        'source-layer': 'water',
        'paint': <String, dynamic>{'fill-color': _water},
      },
      <String, dynamic>{
        'id': 'building',
        'type': 'fill',
        'source': 'openmaptiles',
        'source-layer': 'building',
        'minzoom': 12,
        'paint': <String, dynamic>{
          'fill-color': _building,
          'fill-outline-color': _buildingLine,
        },
      },
      _poiLabelLayer(),
    ],
  };
}

Future<Map<String, dynamic>>? _styleFuture;

/// Applies the full NearZoop treatment to a raw style document: repaint into
/// the palette, silence the highway-shield filters, add the POI/housenumber
/// layers. Exposed for unit tests.
@visibleForTesting
Map<String, dynamic> paintNzStyle(Map<String, dynamic> style) {
  return _enrich(_quietShieldFilters(_repaint(style)));
}

/// The bare-bones fallback style used when the Positron fetch fails.
@visibleForTesting
Map<String, dynamic> minimalNzStyle() => _minimalStyle();

/// The NearZoop-painted map style: Positron fetched once per session,
/// repainted into the app palette and enriched with POI labels. Falls back
/// to the minimal keyless style when the fetch fails (not cached, so a
/// later call retries the fetch).
Future<Map<String, dynamic>> nzMapStyle() {
  final Future<Map<String, dynamic>>? cached = _styleFuture;
  if (cached != null) return cached;
  final Future<Map<String, dynamic>> future = _fetchPaintedStyle();
  _styleFuture = future;
  return future;
}

/// Clears the cached style (used by tests / explicit retries).
@visibleForTesting
void resetNzMapStyleCache() {
  _styleFuture = null;
}

Future<Map<String, dynamic>> _fetchPaintedStyle() async {
  try {
    final http.Response res = await http
        .get(Uri.parse(kPositronStyleUrl))
        .timeout(const Duration(seconds: 5));
    if (res.statusCode != 200) throw Exception('${res.statusCode}');
    final dynamic decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) throw Exception('bad style');
    return paintNzStyle(decoded);
  } catch (_) {
    // Do not cache the fallback — the next call retries the fetch.
    _styleFuture = null;
    return minimalNzStyle();
  }
}
