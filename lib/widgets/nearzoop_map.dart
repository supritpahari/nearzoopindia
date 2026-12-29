import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../src/google_map_style.dart';
import '../src/maps_web_stub.dart'
    if (dart.library.js_interop) '../src/maps_web_impl.dart';

/// A Google Map with the NearZoop overlays, mirroring the website's
/// Google engine (`GoogleCustomerMap.tsx`): the NearZoop styled-maps
/// palette (tan land, white roads, green parks, blue water), the red
/// search-radius ring and the blue user dot.
///
/// The fix may be null (before any location is resolved) — the map then
/// shows the plain style at the fallback center.
class NearZoopMap extends StatefulWidget {
  const NearZoopMap({
    super.key,
    this.center,
    this.fix,
    this.radiusKm = 2.0,
    this.interactive = true,
  });

  final LatLng? center;

  /// The current fix. When set, the radius circle and user dot are
  /// drawn around it, and the camera is re-framed on change.
  final LatLng? fix;

  /// The search radius in km (drives the circle geometry).
  final double radiusKm;

  /// When false the map ignores all touch gestures (pan/zoom/rotate/tilt)
  /// and hides the compass — used on the location-selection screen, where
  /// the map is a backdrop, not a tool.
  final bool interactive;

  @override
  State<NearZoopMap> createState() => _NearZoopMapState();
}

class _NearZoopMapState extends State<NearZoopMap> {
  GoogleMapController? _mapController;
  BitmapDescriptor? _dotIcon;
  // On web the Maps JS API must load before the platform view is built.
  bool _webReady = !kIsWeb;

  static const LatLng _fallbackCenter = LatLng(22.5186, 88.3655);
  static const CircleId _radiusCircleId = CircleId('nz-cust-radius');
  static const MarkerId _dotMarkerId = MarkerId('nz-cust-dot');

  @override
  void initState() {
    super.initState();
    _loadDotIcon();
    if (kIsWeb) {
      ensureMapsApiLoaded().then((_) {
        if (mounted) setState(() => _webReady = true);
      });
    }
  }

  Future<void> _loadDotIcon() async {
    final BitmapDescriptor icon = await _createDotIcon();
    if (!mounted) return;
    setState(() => _dotIcon = icon);
  }

  /// The user dot from the web's `GoogleCustomerMap` HTML pin: soft blue
  /// halo, blue core, white ring — drawn to a bitmap here, since Google's
  /// stock markers can't carry custom markup without a Map ID.
  Future<BitmapDescriptor> _createDotIcon() async {
    const double size = 68;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    // Halo: soft blue disc + faint rim.
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      size / 2,
      Paint()
        ..color = const Color(0xFF3B7FF0).withValues(alpha: 0.22),
    );
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      size / 2 - 1,
      Paint()
        ..color = const Color(0xFF3B7FF0).withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    // Core: blue disc with a white ring.
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      17,
      Paint()
        ..color = const Color(0xFF3B7FF0)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
    );
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      17,
      Paint()..color = const Color(0xFF3B7FF0),
    );
    canvas.drawCircle(
      const Offset(size / 2, size / 2),
      17,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    final ui.Image image = await recorder.endRecording().toImage(68, 68);
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(bytes!.buffer.asUint8List());
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    if (widget.fix != null) _fitToFix();
  }

  @override
  void didUpdateWidget(NearZoopMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fix != widget.fix && widget.fix != null) {
      _fitToFix();
    }
  }

  void _fitToFix() {
    final GoogleMapController? controller = _mapController;
    final LatLng? fix = widget.fix;
    if (controller == null || fix == null) return;
    final double dLat = widget.radiusKm / 111.32;
    final double dLng = widget.radiusKm /
        (111.32 * math.max(math.cos(fix.latitude * math.pi / 180), 0.01));
    final LatLngBounds bounds = LatLngBounds(
      southwest: LatLng(fix.latitude - dLat, fix.longitude - dLng),
      northeast: LatLng(fix.latitude + dLat, fix.longitude + dLng),
    );
    unawaited(
      controller.animateCamera(CameraUpdate.newLatLngBounds(bounds, 64)),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Open on the user's fix when we have one, so the map is already
    // at the real location before the overlays finish loading.
    final LatLng target = widget.fix ?? widget.center ?? _fallbackCenter;
    final LatLng circleCenter = widget.fix ?? _fallbackCenter;
    if (!_webReady) {
      return const ColoredBox(color: Color(0xFFECDCBA));
    }
    return Stack(
      children: <Widget>[
        // Tan backdrop while the map tiles load (the style's land color).
        const ColoredBox(color: Color(0xFFECDCBA)),
        GoogleMap(
          initialCameraPosition: CameraPosition(target: target, zoom: 12.5),
          style: nzGoogleMapStyleJson,
          onMapCreated: _onMapCreated,
          // No Google UI chrome (logo stays — Maps terms require it).
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          streetViewControlEnabled: false,
          fullscreenControlEnabled: false,
          compassEnabled: widget.interactive,
          scrollGesturesEnabled: widget.interactive,
          zoomGesturesEnabled: widget.interactive,
          rotateGesturesEnabled: widget.interactive,
          tiltGesturesEnabled: widget.interactive,
          circles: <Circle>{
            Circle(
              circleId: _radiusCircleId,
              center: circleCenter,
              radius: widget.radiusKm * 1000,
              strokeColor: const Color(0xFFFB4B32),
              strokeWidth: 4,
              fillColor: Colors.transparent,
            ),
          },
          markers: <Marker>{
            if (widget.fix != null && _dotIcon != null)
              Marker(
                markerId: _dotMarkerId,
                position: widget.fix!,
                icon: _dotIcon!,
                anchor: const Offset(0.5, 0.5),
                flat: true,
                zIndexInt: 2,
              ),
          },
        ),
      ],
    );
  }
}
