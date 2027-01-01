import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../src/google_map_style.dart';
import '../src/maps_web_stub.dart'
    if (dart.library.js_interop) '../src/maps_web_impl.dart';

/// The camera auto-zooms to fit the radius circle (on load, on a new
/// fix, and debounced while the radius slider moves), so the circle is
/// always fully in frame. The circle itself is a native Google
/// [Circle] in real metres, so it stays geographically true against
/// the streets at whatever zoom the fit chooses: e.g. at 0.5 km the
/// map zooms in and the ring spans a real 1 km across. The ring is a
/// dotted polyline whose dots march around the circle (the pattern
/// start rotates over time), so the outline feels alive.

/// A speech-bubble price pill anchored to a real [LatLng] on the map.
/// Rendered as a native [Marker] (bitmap icon), so it pans and zooms
/// with the map and stays fixed to its shop's location.
class NearZoopMapPin {
  const NearZoopMapPin({
    required this.id,
    required this.position,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  final String id;
  final LatLng position;
  final String label;
  final bool selected;
  final VoidCallback? onTap;
}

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
    this.pins = const <NearZoopMapPin>[],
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

  /// Offer pills anchored to shop locations (Home screen). Empty on
  /// the location-selection screen, which has no pills.
  final List<NearZoopMapPin> pins;

  @override
  State<NearZoopMap> createState() => _NearZoopMapState();
}

class _NearZoopMapState extends State<NearZoopMap> {
  GoogleMapController? _mapController;
  BitmapDescriptor? _dotIcon;
  final Map<String, BitmapDescriptor> _pinIcons = <String, BitmapDescriptor>{};
  final Set<String> _loadingPins = <String>{};

  /// Initial zoom guess for the current radius/width, recomputed in
  /// build; refined by the fit-to-circle animation on map creation.
  double _zoom = 15;
  Timer? _fitTimer;
  // On web the Maps JS API must load before the platform view is built.
  // If it cannot load (no GOOGLE_MAPS_API_KEY define, offline, bad key)
  // we show a placeholder instead of building a GoogleMap, which would
  // crash accessing the undefined `google.maps` JS global.
  bool _webReady = !kIsWeb;
  bool _webFailed = false;

  static const LatLng _fallbackCenter = LatLng(22.5186, 88.3655);
  static const PolylineId _radiusPolylineId = PolylineId('nz-cust-radius');

  /// Rotation phase (radians) of the dotted radius ring.
  double _ringPhase = 0;
  Timer? _ringTimer;
  static const MarkerId _dotMarkerId = MarkerId('nz-cust-dot');

  @override
  void initState() {
    super.initState();
    _loadDotIcon();
    _ensurePinIcons(widget.pins);
    if (kIsWeb) {
      ensureMapsApiLoaded().then((bool ok) {
        if (!mounted) return;
        setState(() {
          _webReady = ok;
          _webFailed = !ok;
        });
      });
    }
  }

  static String _pinKey(NearZoopMapPin pin) =>
      '${pin.label}|${pin.selected ? 1 : 0}';

  void _ensurePinIcons(List<NearZoopMapPin> pins) {
    for (final NearZoopMapPin pin in pins) {
      final String key = _pinKey(pin);
      if (_pinIcons.containsKey(key) || _loadingPins.contains(key)) {
        continue;
      }
      _loadingPins.add(key);
      _createPinIcon(pin.label, pin.selected).then((BitmapDescriptor icon) {
        _loadingPins.remove(key);
        if (!mounted) return;
        setState(() => _pinIcons[key] = icon);
      });
    }
  }

  /// Speech-bubble pill bitmap (white, or yellow when selected) with
  /// ink border, hard shadow and a tail whose tip is the anchor point.
  /// Drawn at 3x, rendered at logical size (see BitmapDescriptor.bytes).
  Future<BitmapDescriptor> _createPinIcon(String label, bool selected) async {
    const double scale = 3;
    const double fontSize = 17;
    const double padX = 16;
    const double padY = 9;
    const double tailH = 12;
    final Color bg = selected ? const Color(0xFFFFC631) : Colors.white;
    const Color ink = Color(0xFF1B1A17);

    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w800,
          fontSize: fontSize,
          color: ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final double logicalW = painter.width + padX * 2;
    final double bubbleH = painter.height + padY * 2;
    final double logicalH = bubbleH + tailH;
    final double shadow = 2 * scale;

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final Rect bubble = Rect.fromLTWH(
      shadow,
      shadow,
      logicalW * scale,
      bubbleH * scale,
    );
    final RRect rrect = RRect.fromRectAndRadius(
      bubble,
      Radius.circular(bubbleH * scale / 2),
    );
    final double cx = shadow + logicalW * scale / 2;
    final double tailTipY = shadow + logicalH * scale;
    final Path tail = Path()
      ..moveTo(cx - 7 * scale, bubble.bottom - 2 * scale)
      ..lineTo(cx, tailTipY)
      ..lineTo(cx + 7 * scale, bubble.bottom - 2 * scale)
      ..close();

    // Hard shadow (offset copy in ink, fill only).
    final Paint shadowFill = Paint()..color = ink;
    canvas.save();
    canvas.translate(shadow, shadow);
    canvas.drawRRect(rrect, shadowFill);
    canvas.drawPath(tail, shadowFill);
    canvas.restore();

    // Bubble + tail fill, then ink outlines (tail sides only, so no
    // line crosses the bubble interior).
    final Paint fill = Paint()..color = bg;
    canvas.drawPath(tail, fill);
    canvas.drawRRect(rrect, fill);
    final Paint stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7 * scale
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(rrect, stroke);
    canvas.drawLine(
      Offset(cx - 7 * scale, bubble.bottom - 2 * scale),
      Offset(cx, tailTipY),
      stroke,
    );
    canvas.drawLine(
      Offset(cx, tailTipY),
      Offset(cx + 7 * scale, bubble.bottom - 2 * scale),
      stroke,
    );

    painter.paint(canvas, Offset(shadow + padX * scale, shadow + padY * scale));

    final int imgW = (logicalW * scale + shadow).ceil() + 4;
    final int imgH = (logicalH * scale + shadow).ceil() + 4;
    final ui.Image image = await recorder.endRecording().toImage(imgW, imgH);
    final ByteData? bytes = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    return BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      width: logicalW + shadow / scale + 4 / scale,
      height: logicalH + shadow / scale + 4 / scale,
    );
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
      Paint()..color = const Color(0xFF3B7FF0).withValues(alpha: 0.22),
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
    final ByteData? bytes = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    // Drawn at 2x (68px) for crispness, rendered at 34 logical px
    // (the web engine's HTML pin size) — otherwise the dot renders
    // at twice its intended size, especially on web.
    return BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      width: 34,
      height: 34,
    );
  }

  /// Centre the radius circle is drawn around.
  LatLng get _effectiveCenter => widget.fix ?? widget.center ?? _fallbackCenter;

  /// Zoom at which a [diameterKm] span fills 85% of [widthPx] at
  /// [latitude] — the starting guess the fit-to-circle animation refines.
  static double _zoomForSpan(
    double widthPx,
    double latitude,
    double diameterKm,
  ) {
    if (widthPx <= 0) return 15;
    final double metersPerPixel = diameterKm * 1000 / (widthPx * 0.85);
    final double equatorial = 156543.03392 * math.cos(latitude * math.pi / 180);
    final double zoom = math.log(equatorial / metersPerPixel) / math.ln2;
    return zoom.clamp(2, 21);
  }

  @override
  void dispose() {
    _fitTimer?.cancel();
    _ringTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Spin the dotted ring unless the user prefers reduced motion.
    final bool reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (!reduceMotion && _ringTimer == null) {
      _ringTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        setState(() {
          // Slow march — a fast spin reads as noise on the map.
          // 250 ms ticks keep the GoogleMap rebuild cheap.
          _ringPhase = (_ringPhase + 0.02) % (2 * math.pi);
          _cachedPolylines = null;
        });
      });
    }
  }

  /// Cached polyline set — rebuilt only when the phase/center
  /// changes, so the platform view isn't handed a new set identity
  /// every frame.
  Set<Polyline>? _cachedPolylines;
  LatLng? _cachedRingCenter;
  double? _cachedRingRadius;

  Set<Polyline> _ringPolylines(LatLng center) {
    if (_cachedPolylines != null &&
        _cachedRingCenter == center &&
        _cachedRingRadius == widget.radiusKm) {
      return _cachedPolylines!;
    }
    final Set<Polyline> set = <Polyline>{
      Polyline(
        polylineId: _radiusPolylineId,
        points: _ringPoints(center),
        // Thin, soft dots — fat hard-red dots read as a
        // fence around the map instead of a boundary hint.
        color: const Color(0xFFF2664D).withValues(alpha: 0.9),
        width: 3,
        patterns: const <PatternItem>[PatternItem.dot],
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
    _cachedRingCenter = center;
    _cachedRingRadius = widget.radiusKm;
    _cachedPolylines = set;
    return set;
  }

  /// Points around the radius circle, rotated by [_ringPhase] so the
  /// dotted pattern appears to march around the ring.
  List<LatLng> _ringPoints(LatLng center) {
    final double dLat = widget.radiusKm / 111.32;
    final double dLng =
        widget.radiusKm /
        (111.32 * math.max(math.cos(center.latitude * math.pi / 180), 0.01));
    const int segments = 120;
    final List<LatLng> points = <LatLng>[
      for (int i = 0; i < segments; i++)
        LatLng(
          center.latitude +
              dLat * math.sin(_ringPhase + i * 2 * math.pi / segments),
          center.longitude +
              dLng * math.cos(_ringPhase + i * 2 * math.pi / segments),
        ),
    ];
    points.add(points.first);
    return points;
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    // Auto-zoom: fit the full radius circle in frame.
    _fitToCircle();
  }

  @override
  void didUpdateWidget(NearZoopMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensurePinIcons(widget.pins);
    if (oldWidget.fix != widget.fix && widget.fix != null) {
      _fitTimer?.cancel();
      _fitToCircle();
    } else if (oldWidget.radiusKm != widget.radiusKm) {
      // Auto-zoom as the radius changes: debounce while the slider
      // moves, then fit once it settles.
      _fitTimer?.cancel();
      _fitTimer = Timer(const Duration(milliseconds: 120), _fitToCircle);
    }
  }

  void _fitToCircle() {
    final GoogleMapController? controller = _mapController;
    if (controller == null) return;
    final LatLng center = _effectiveCenter;
    final double dLat = widget.radiusKm / 111.32;
    final double dLng =
        widget.radiusKm /
        (111.32 * math.max(math.cos(center.latitude * math.pi / 180), 0.01));
    final LatLngBounds bounds = LatLngBounds(
      southwest: LatLng(center.latitude - dLat, center.longitude - dLng),
      northeast: LatLng(center.latitude + dLat, center.longitude + dLng),
    );
    unawaited(
      controller.animateCamera(CameraUpdate.newLatLngBounds(bounds, 32)),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Open on the user's fix when we have one, so the map is already
    // at the real location before the overlays finish loading.
    final LatLng target = _effectiveCenter;
    final LatLng circleCenter = _effectiveCenter;
    // Starting zoom for this radius/width; the fit-to-circle
    // animation in onMapCreated refines it to the exact bounds.
    _zoom = _zoomForSpan(
      MediaQuery.sizeOf(context).width,
      target.latitude,
      widget.radiusKm * 2,
    );
    if (_webFailed) {
      return const ColoredBox(
        color: Color(0xFFECDCBA),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.map_outlined, size: 40, color: Color(0xFF6A6152)),
              SizedBox(height: 8),
              Text(
                'Map unavailable',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: Color(0xFF6A6152),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (!_webReady) {
      return const ColoredBox(color: Color(0xFFECDCBA));
    }
    return Stack(
      children: <Widget>[
        // Tan backdrop while the map tiles load (the style's land color).
        const ColoredBox(color: Color(0xFFECDCBA)),
        GoogleMap(
          initialCameraPosition: CameraPosition(target: target, zoom: _zoom),
          style: nzGoogleMapStyleJson,
          onMapCreated: _onMapCreated,
          // No Google UI chrome at all: no compass, zoom controls,
          // toolbar, Street View, fullscreen or my-location button,
          // and (when not interactive) no gestures either. The small
          // "Google" logo/attribution is rendered by the SDK itself
          // and cannot be removed — Google Maps terms require it.
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
          // 3D building footprints (styled in google_map_style.dart).
          buildingsEnabled: true,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          streetViewControlEnabled: false,
          fullscreenControlEnabled: false,
          // No compass and no web camera/move control on any screen —
          // the designs' only map chrome is our own round buttons.
          // (Gestures are separate: they still follow `interactive`.)
          compassEnabled: false,
          webCameraControlEnabled: false,
          scrollGesturesEnabled: widget.interactive,
          zoomGesturesEnabled: widget.interactive,
          rotateGesturesEnabled: widget.interactive,
          tiltGesturesEnabled: widget.interactive,
          // Radius ring as a dotted polyline (Google Circle has no
          // dash pattern); rotating the points spins the dots.
          polylines: _ringPolylines(circleCenter),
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
            // Offer pills: native markers at each shop's LatLng, so
            // they stay glued to their location at any pan/zoom.
            for (final NearZoopMapPin pin in widget.pins)
              if (_pinIcons[_pinKey(pin)] != null)
                Marker(
                  markerId: MarkerId('nz-pin-${pin.id}'),
                  position: pin.position,
                  icon: _pinIcons[_pinKey(pin)]!,
                  anchor: const Offset(0.5, 1.0),
                  flat: true,
                  zIndexInt: pin.selected ? 3 : 2,
                  onTap: pin.onTap,
                ),
          },
        ),
      ],
    );
  }
}
