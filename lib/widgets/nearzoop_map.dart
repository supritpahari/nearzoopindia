import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../src/map_geojson.dart';
import '../src/map_style.dart';

/// Source and layer ids, mirroring the web engine's constants
/// (CustomerMap.tsx: RADIUS_SRC / DOT_SRC and the nz-cust-* layers).
const String kRadiusSourceId = 'nz-cust-radius';
const String kDotSourceId = 'nz-cust-dot';

/// A MapLibre GL map with the NearZoop-painted overlays:
/// the dashed red search-radius circle (a GeoJSON polygon), the user's
/// blue dot with halo, and the camera re-framed around the circle when
/// the fix or radius changes (ported from `src/screens/CustomerMap.tsx`).
///
/// The fix may be null (before any location is resolved) — the map then
/// shows the plain style with the fallback center.
class NearZoopMap extends StatefulWidget {
  const NearZoopMap({
    super.key,
    this.center,
    this.styleUrl,
    this.fix,
    this.radiusKm = 2.0,
  });

  final LatLng? center;

  /// Optional explicit style (URL or raw JSON). When null, the map uses the
  /// NearZoop-painted Positron style from `nzMapStyle()` — the same palette,
  /// POI labels and fallback as the website's `maplibreUtils.ts`.
  final String? styleUrl;

  /// The current fix. When set, the radius circle and user dot are
  /// drawn around it, and the camera is re-framed on change.
  final LatLng? fix;

  /// The search radius in km (drives the circle geometry).
  final double radiusKm;

  @override
  State<NearZoopMap> createState() => _NearZoopMapState();
}

class _NearZoopMapState extends State<NearZoopMap> {
  MapLibreMapController? _mapController;
  bool _sourcesAdded = false;
  Map<String, dynamic>? _paintedStyle;

  static const LatLng _fallbackCenter = LatLng(22.5186, 88.3655);

  @override
  void initState() {
    super.initState();
    if (widget.styleUrl == null) _loadStyle();
  }

  Future<void> _loadStyle() async {
    final Map<String, dynamic> style = await nzMapStyle();
    if (!mounted || identical(style, _paintedStyle)) return;
    setState(() => _paintedStyle = style);
  }

  @override
  void didUpdateWidget(NearZoopMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fix != widget.fix || oldWidget.radiusKm != widget.radiusKm) {
      _syncSources();
    }
    if (oldWidget.fix != widget.fix && widget.fix != null) {
      _fitToFix();
    }
  }

  void _onMapCreated(MapLibreMapController controller) {
    _mapController = controller;
  }

  void _onStyleLoaded() {
    _ensureSources();
  }

  Future<void> _ensureSources() async {
    if (_sourcesAdded || _mapController == null) return;
    try {
      final MapLibreMapController controller = _mapController!;
      await controller.addGeoJsonSource(
        kRadiusSourceId,
        circleData(widget.fix, widget.radiusKm),
      );
      await controller.addGeoJsonSource(kDotSourceId, dotData(widget.fix));
      await controller.addLineLayer(
        kRadiusSourceId,
        'nz-cust-radius-line',
        LineLayerProperties(
          lineColor: const Color(0xFFFB4B32),
          lineWidth: 3.5,
          lineDasharray: const <double>[2.2, 1.6],
          lineCap: 'round',
        ),
      );
      await controller.addCircleLayer(
        kDotSourceId,
        'nz-cust-dot-halo',
        CircleLayerProperties(
          circleRadius: 17,
          circleColor: const Color(0xFF3B7FF0),
          circleOpacity: 0.22,
          circleStrokeWidth: 1,
          circleStrokeColor: const Color(0xFF3B7FF0),
          circleStrokeOpacity: 0.35,
        ),
      );
      await controller.addCircleLayer(
        kDotSourceId,
        'nz-cust-dot',
        CircleLayerProperties(
          circleRadius: 8.5,
          circleColor: const Color(0xFF3B7FF0),
          circleStrokeWidth: 2.5,
          circleStrokeColor: const Color(0xFFFFFFFF),
        ),
      );
      _sourcesAdded = true;
      await _syncSources();
      // Frame the circle on load when the fix is already known (the web
      // fits bounds on load and on every fit-key bump).
      if (widget.fix != null) _fitToFix();
    } catch (_) {
      // Style not ready (or map disposed) — overlays are skipped.
    }
  }

  Future<void> _syncSources() async {
    if (!_sourcesAdded || _mapController == null) return;
    final MapLibreMapController controller = _mapController!;
    await controller.setGeoJsonSource(
      kRadiusSourceId,
      circleData(widget.fix, widget.radiusKm),
    );
    await controller.setGeoJsonSource(kDotSourceId, dotData(widget.fix));
  }

  void _fitToFix() {
    final MapLibreMapController? controller = _mapController;
    final LatLng? fix = widget.fix;
    if (controller == null || fix == null) return;
    final double dLat = widget.radiusKm / 111.32;
    final double dLng = widget.radiusKm /
        (111.32 * math.max(math.cos(fix.latitude * math.pi / 180), 0.01));
    // LatLng takes (latitude, longitude) — do not swap.
    final LatLngBounds bounds = LatLngBounds(
      southwest: LatLng(fix.latitude - dLat, fix.longitude - dLng),
      northeast: LatLng(fix.latitude + dLat, fix.longitude + dLng),
    );
    unawaited(
      controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          bounds,
          left: 64,
          top: 64,
          right: 64,
          bottom: 64,
        ),
        duration: const Duration(milliseconds: 650),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final LatLng target = widget.center ?? _fallbackCenter;
    final String? style =
        widget.styleUrl ?? (_paintedStyle == null ? null : jsonEncode(_paintedStyle));
    if (style == null) {
      // Tan backdrop while the painted Positron style is being fetched.
      return const ColoredBox(color: kNzMapBackdrop);
    }
    return MapLibreMap(
      styleString: style,
      initialCameraPosition: CameraPosition(target: target, zoom: 12.5),
      attributionEnabled: true,
      onMapCreated: _onMapCreated,
      onStyleLoadedCallback: _onStyleLoaded,
    );
  }
}
