import 'src/analytics.dart';

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'sign_in_screen.dart';
import 'src/google_map_style.dart';
import 'src/maps_web_stub.dart'
    if (dart.library.js_interop) 'src/maps_web_impl.dart';
import 'widgets/tap_feedback.dart';

/// What "Use this spot" hands back.
class PinDropResult {
  const PinDropResult({
    required this.fix,
    required this.place,
    required this.radiusKm,
  });

  final LatLng fix;
  final String place;
  final double radiusKm;
}

/// Drop-a-pin screen (design "13 _ Change location _ pin"): a full-screen
/// interactive map with a centre red pin and the dashed radius ring; the
/// bottom card names the pinned spot (reverse-geocoded as the camera
/// settles) and "Use this spot" confirms it.
class PinDropScreen extends StatefulWidget {
  const PinDropScreen({
    super.key,
    required this.initialFix,
    required this.radiusKm,
    this.useRealMap = true,
  });

  final LatLng initialFix;
  final double radiusKm;
  final bool useRealMap;

  @override
  State<PinDropScreen> createState() => _PinDropScreenState();
}

class _PinDropScreenState extends State<PinDropScreen> {
  static const Color kCream = Color(0xFFFFF4E0);
  static const Color kWhite = Color(0xFFFFFFFF);
  static const Color kInk = Color(0xFF1B1A17);
  static const Color kMuted = Color(0xFF6A6152);
  static const Color kOrange = Color(0xFFFF4B2B);

  BitmapDescriptor? _pinIcon;
  late LatLng _target;
  String _title = 'Pinned spot';
  String _subtitle = 'Finding place…';

  /// Estimated place name for the current pin (shown in location pills
  /// after confirming) — never raw coordinates.
  String _placeName = '';
  Timer? _geocodeTimer;
  // Web: the Maps JS API must load before GoogleMap is built, or the
  // platform view crashes on the undefined `google.maps` global.
  bool _webReady = !kIsWeb;
  bool _webFailed = false;

  @override
  void initState() {
    super.initState();
    trackScreen('pin_drop');
    _target = widget.initialFix;
    _loadPinIcon();
    _reverseGeocode(_target);
    if (kIsWeb && widget.useRealMap) {
      ensureMapsApiLoaded().then((bool ok) {
        if (!mounted) return;
        setState(() {
          _webReady = ok;
          _webFailed = !ok;
        });
      });
    }
  }

  @override
  void dispose() {
    _geocodeTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadPinIcon() async {
    final BitmapDescriptor icon = await _createPinIcon();
    if (!mounted) return;
    setState(() => _pinIcon = icon);
  }

  /// Red teardrop with a white centre dot (the design's pin), drawn at
  /// 2x for crispness and anchored by its tip.
  Future<BitmapDescriptor> _createPinIcon() async {
    const double w = 72;
    const double h = 96;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final Paint pinPaint = Paint()
      ..color = kOrange
      ..style = PaintingStyle.fill;
    final Paint strokePaint = Paint()
      ..color = kInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round;
    final Path path = Path()
      ..moveTo(w / 2, h - 4)
      ..cubicTo(w * 0.08, h * 0.62, w * 0.06, h * 0.46, w * 0.06, h * 0.34)
      ..arcToPoint(
        Offset(w * 0.94, h * 0.34),
        radius: const Radius.circular(30),
        largeArc: true,
        clockwise: true,
      )
      ..cubicTo(w * 0.92, h * 0.62, w * 0.92, h * 0.62, w / 2, h - 4);
    canvas.drawPath(path, pinPaint);
    canvas.drawPath(path, strokePaint);
    canvas.drawCircle(Offset(w / 2, h * 0.34), 13, Paint()..color = kWhite);
    final ui.Image image = await recorder.endRecording().toImage(72, 96);
    final ByteData? bytes = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    // Drawn at 2x (72x96) for crispness, but rendered at 36x48 logical
    // px — without explicit width/height the platform view uses the
    // bitmap's natural pixel size, making the pin enormous on web.
    return BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      width: 36,
      height: 48,
    );
  }

  void _onCameraMove(CameraPosition position) {
    setState(() => _target = position.target);
  }

  void _onCameraIdle() {
    // Debounce the reverse geocode until the camera settles.
    _geocodeTimer?.cancel();
    _geocodeTimer = Timer(const Duration(milliseconds: 500), () {
      _reverseGeocode(_target);
    });
  }

  Future<void> _reverseGeocode(LatLng target) async {
    try {
      final List<Placemark> marks = await Geocoding().placemarkFromCoordinates(
        target.latitude,
        target.longitude,
      );
      if (!mounted || marks.isEmpty) return;
      final Placemark m = marks.first;
      final String name = _firstNonEmpty(<String?>[
        m.street,
        m.name,
        m.locality,
        m.subLocality,
      ]);
      final String area = _firstNonEmpty(<String?>[
        m.locality,
        m.administrativeArea,
      ]);
      final String pin = (m.postalCode ?? '').trim();
      setState(() {
        _title = name.isEmpty ? 'Pinned spot' : 'Near $name';
        // Estimated place name for location pills: locality-ish first,
        // never raw coordinates.
        _placeName = _firstNonEmpty(<String?>[
          m.subLocality,
          m.locality,
          m.administrativeArea,
          name,
        ]);
        final String tail = <String>[
          if (area.isNotEmpty) area,
          if (pin.isNotEmpty) pin,
        ].join(' ');
        _subtitle = tail.isEmpty
            ? '${widget.radiusKm.toStringAsFixed(widget.radiusKm % 1 == 0 ? 0 : 1)} km radius'
            : '$tail · ${widget.radiusKm.toStringAsFixed(widget.radiusKm % 1 == 0 ? 0 : 1)} km radius';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _subtitle = '${widget.radiusKm} km radius';
      });
    }
  }

  String _firstNonEmpty(List<String?> values) {
    for (final String? v in values) {
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final double u = MediaQuery.sizeOf(context).width / 396;
    return Scaffold(
      backgroundColor: kCream,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: widget.useRealMap && _webReady
                ? GoogleMap(
                    style: nzGoogleMapStyleJson,
                    initialCameraPosition: CameraPosition(
                      target: widget.initialFix,
                      zoom: 15,
                    ),
                    onMapCreated: (_) {},
                    onCameraMove: _onCameraMove,
                    onCameraIdle: _onCameraIdle,
                    myLocationEnabled: false,
                    myLocationButtonEnabled: false,
                    buildingsEnabled: true,
                    zoomControlsEnabled: false,
                    mapToolbarEnabled: false,
                    compassEnabled: false,
                    circles: <Circle>{
                      Circle(
                        circleId: const CircleId('nz-pin-radius'),
                        center: _target,
                        radius: widget.radiusKm * 1000,
                        strokeColor: kOrange,
                        strokeWidth: 3,
                        fillColor: Colors.transparent,
                      ),
                    },
                    markers: <Marker>{
                      if (_pinIcon != null)
                        Marker(
                          markerId: const MarkerId('nz-pin'),
                          position: _target,
                          icon: _pinIcon!,
                          anchor: const Offset(0.5, 1.0),
                          flat: true,
                        ),
                    },
                  )
                : (!widget.useRealMap || _webFailed)
                ? Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: Image.asset(
                          'assets/images/location_map.png',
                          fit: BoxFit.cover,
                          isAntiAlias: true,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                      // Static design-mock pin + dashed radius (the real
                      // map draws the Google marker + Circle instead).
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _PinDashedCirclePainter(fill: false),
                        ),
                      ),
                      Positioned(
                        left: MediaQuery.sizeOf(context).width / 2 - 28 * u,
                        top: MediaQuery.sizeOf(context).height * 0.42 - 28 * u,
                        child: Icon(Icons.place, size: 56 * u, color: kOrange),
                      ),
                    ],
                  )
                // Web map still loading (or unavailable key handled
                // above by the mock): plain tan backdrop.
                : const ColoredBox(color: Color(0xFFECDCBA)),
          ),
          // Back button
          Positioned(
            left: 14 * u,
            top: insets.top + 10 * u,
            child: TapFeedback.pill(
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: 48 * u,
                height: 48 * u,
                decoration: BoxDecoration(
                  color: kWhite,
                  shape: BoxShape.circle,
                  border: Border.all(color: kInk, width: 1.8 * u),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: kInk,
                      offset: Offset(2.5 * u, 2.5 * u),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Icon(
                  Icons.arrow_back_ios_new,
                  size: 18 * u,
                  color: kInk,
                ),
              ),
            ),
          ),
          // Bottom card
          Positioned(
            left: 14 * u,
            right: 14 * u,
            bottom: insets.bottom + 16 * u,
            child: Container(
              decoration: BoxDecoration(
                color: kWhite,
                borderRadius: BorderRadius.circular(18 * u),
                border: Border.all(color: kInk, width: 2 * u),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: kInk,
                    offset: Offset(3 * u, 3 * u),
                    blurRadius: 0,
                  ),
                ],
              ),
              padding: EdgeInsets.all(18 * u),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'PINNED SPOT',
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontWeight: FontWeight.w500,
                      fontSize: 11 * u,
                      letterSpacing: 1.6 * u,
                      color: kMuted,
                    ),
                  ),
                  SizedBox(height: 4 * u),
                  Text(
                    _title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w900,
                      fontSize: 22 * u,
                      letterSpacing: -0.5 * u,
                      color: kInk,
                    ),
                  ),
                  SizedBox(height: 2 * u),
                  Text(
                    _subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 13.5 * u,
                      height: 1.3,
                      color: kMuted,
                    ),
                  ),
                  SizedBox(height: 14 * u),
                  SignInCta(
                    label: 'Use this spot',
                    onTap: () => Navigator.of(context).pop(
                      PinDropResult(
                        fix: _target,
                        place: _placeName.isNotEmpty
                            ? _placeName
                            : _title.replaceFirst('Near ', ''),
                        radiusKm: widget.radiusKm,
                      ),
                    ),
                    width: double.infinity,
                    height: 52 * u,
                    fontSize: 16 * u,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashed red radius ring for the static design-map mock (the real map
/// draws a Google Circle instead). Parametric dashes in device space so
/// the stroke width stays constant.
class _PinDashedCirclePainter extends CustomPainter {
  const _PinDashedCirclePainter({required this.fill});

  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = const Color(0xFFFF4B2B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final Offset center = Offset(size.width / 2, size.height * 0.42);
    final double radius = size.width * 0.42;
    const int segments = 72;
    for (int i = 0; i < segments; i += 2) {
      final double a0 = i / segments * 2 * 3.14159265;
      final double a1 = (i + 1) / segments * 2 * 3.14159265;
      canvas.drawLine(
        Offset(
          center.dx + radius * math.cos(a0),
          center.dy + radius * math.sin(a0),
        ),
        Offset(
          center.dx + radius * math.cos(a1),
          center.dy + radius * math.sin(a1),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PinDashedCirclePainter old) => false;
}
