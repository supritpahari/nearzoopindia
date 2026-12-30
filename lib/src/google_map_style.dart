import 'dart:convert';

/// The NearZoop styled-maps palette for Google Maps, ported verbatim from
/// the website's `NZ_GOOGLE_STYLE` (`nearzoopweb/src/business/googleMaps.ts`):
/// tan land, cream label halos, olive label ink, white roads with tan
/// casings, green parks, blue water. Single source of truth for both
/// Google Maps screens in the app.
const List<Map<String, Object>> _nzGoogleStyle = <Map<String, Object>>[
  // Base: tan land, cream label halos, olive label ink.
  {
    'elementType': 'geometry',
    'stylers': [
      {'color': '#ecdcba'},
    ],
  },
  {
    'elementType': 'labels.text.stroke',
    'stylers': [
      {'color': '#fff8e6'},
    ],
  },
  {
    'elementType': 'labels.text.fill',
    'stylers': [
      {'color': '#7c6b4d'},
    ],
  },
  // Administrative borders: olive.
  {
    'featureType': 'administrative',
    'elementType': 'geometry.stroke',
    'stylers': [
      {'color': '#b3a37e'},
    ],
  },
  // Buildings: clearly deeper tan fill with a darker outline than the
  // surrounding land, so individual footprints read as structures
  // instead of washing into the blocks (Google only draws footprints
  // at higher zooms).
  {
    'featureType': 'landscape.man_made',
    'elementType': 'geometry.fill',
    'stylers': [
      {'color': '#d9b78a'},
    ],
  },
  {
    'featureType': 'landscape.man_made',
    'elementType': 'geometry.stroke',
    'stylers': [
      {'color': '#a9854f'},
    ],
  },
  {
    'featureType': 'landscape.natural',
    'elementType': 'geometry',
    'stylers': [
      {'color': '#ecdcba'},
    ],
  },
  {
    'featureType': 'landscape.natural.landcover',
    'elementType': 'geometry',
    'stylers': [
      {'color': '#ecdcba'},
    ],
  },
  // Points of interest: soft tan parcels, parks green — but POI
  // icons and labels are hidden so places aren't clickable and
  // tapping the map never opens Google's place info window.
  {
    'featureType': 'poi',
    'elementType': 'geometry',
    'stylers': [
      {'color': '#e4d2ac'},
    ],
  },
  {
    'featureType': 'poi',
    'elementType': 'labels.icon',
    'stylers': [
      {'visibility': 'off'},
    ],
  },
  {
    'featureType': 'poi.business',
    'elementType': 'labels.icon',
    'stylers': [
      {'visibility': 'off'},
    ],
  },
  {
    'featureType': 'poi.park',
    'elementType': 'geometry',
    'stylers': [
      {'color': '#d4eac2'},
    ],
  },
  {
    'featureType': 'poi.park',
    'elementType': 'labels.text.fill',
    'stylers': [
      {'visibility': 'off'},
    ],
  },
  {
    'featureType': 'poi.business',
    'elementType': 'labels.text.fill',
    'stylers': [
      {'visibility': 'off'},
    ],
  },
  // Roads: white fills with tan casings.
  {
    'featureType': 'road',
    'elementType': 'geometry.fill',
    'stylers': [
      {'color': '#ffffff'},
    ],
  },
  {
    'featureType': 'road',
    'elementType': 'geometry.stroke',
    'stylers': [
      {'color': '#d9c49b'},
    ],
  },
  {
    'featureType': 'road',
    'elementType': 'labels.text.fill',
    'stylers': [
      {'color': '#8a7a5b'},
    ],
  },
  // Rail and transit: tan lines, no icons.
  {
    'featureType': 'transit',
    'elementType': 'geometry',
    'stylers': [
      {'color': '#cdbd93'},
    ],
  },
  {
    'featureType': 'transit',
    'elementType': 'labels.icon',
    'stylers': [
      {'visibility': 'off'},
    ],
  },
  {
    'featureType': 'transit.station',
    'elementType': 'labels.text.fill',
    'stylers': [
      {'color': '#8a7a5b'},
    ],
  },
  // Water: design blue.
  {
    'featureType': 'water',
    'elementType': 'geometry.fill',
    'stylers': [
      {'color': '#a9d3ee'},
    ],
  },
  {
    'featureType': 'water',
    'elementType': 'labels.text.fill',
    'stylers': [
      {'color': '#4f7fa8'},
    ],
  },
];

/// The style as the JSON string `GoogleMap(style:)` expects.
final String nzGoogleMapStyleJson = jsonEncode(_nzGoogleStyle);
