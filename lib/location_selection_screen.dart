import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import 'location_service.dart';
import 'home_screen.dart';
import 'widgets/nearzoop_map.dart';
import 'widgets/tap_feedback.dart';

/// Location selection screen: interactive map, radius slider, permission sheet,
/// locality picker and fix banner.
class LocationSelectionScreen extends StatefulWidget {
  const LocationSelectionScreen({
    super.key,
    this.animateMapPulse = true,
    this.initialBanner = '',
    this.useRealMap = true,
  });

  final bool animateMapPulse;
  final String initialBanner;
  final bool useRealMap;

  @override
  State<LocationSelectionScreen> createState() =>
      _LocationSelectionScreenState();
}

const List<String> _localities = <String>[
  'Gariahat',
  'Ballygunge',
  'Park Street',
  'Salt Lake',
  'New Town',
  'Behala',
  'Bhowanipore',
  'Bhukailash',
  'Howrah',
  'Kolkata',
];

class _LocationSelectionScreenState extends State<LocationSelectionScreen>
    with SingleTickerProviderStateMixin {
  static const Color kCream = Color(0xFFFFF4E0);
  static const Color kWhite = Color(0xFFFFFFFF);
  static const Color kInk = Color(0xFF1B1A17);
  static const Color kMuted = Color(0xFF6A6152);
  static const Color kMapBlue = Color(0xFF2B7BF2);

  static const double _designWidth = 1188;
  static const double _designHeight = 2436;
  static const double _mapHeight = 900;
  static const double _minKm = 0.5;
  static const double _maxKm = 10.0;
  static const double _stepKm = 0.5;

  double _radiusKm = 2.0;
  LatLng? _fix;
  late String _bannerText;
  bool _busy = false;

  // Overlays
  bool _showPermission = false;
  bool _precise = true;
  bool _showLocality = false;
  String _localityQuery = '';
  String? _confirmPlace;

  late final TextEditingController _searchController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _bannerText = widget.initialBanner;
    _searchController = TextEditingController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (widget.animateMapPulse &&
        !reduceMotion &&
        !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  String get _radiusLabel =>
      '${(_radiusKm % 1 == 0 ? _radiusKm.toStringAsFixed(0) : _radiusKm.toStringAsFixed(1))} km';

  List<String> get _filteredLocalities {
    final String q = _localityQuery.trim().toLowerCase();
    if (q.isEmpty) return _localities;
    return _localities
        .where((String name) => name.toLowerCase().contains(q))
        .toList();
  }

  Future<void> _fetchLocation({bool fromPermissionSheet = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _bannerText = 'Finding your location…';
    });
    LocationResult result;
    try {
      result = await resolveCurrentLocation();
    } catch (_) {
      result = const LocationResult(LocationStatus.failed, null);
    }
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result.status) {
      case LocationStatus.found:
        if (fromPermissionSheet) {
          setState(() => _showPermission = false);
        }
        final String place = (result.place ?? '').trim();
        if (result.lat != null && result.lng != null) {
          setState(() => _fix = LatLng(result.lat!, result.lng!));
        }
        setState(() {
          _bannerText = '';
          _confirmPlace = place.isEmpty ? 'your current position' : place;
        });
      case LocationStatus.permissionDenied:
      case LocationStatus.blockedByBrowser:
      case LocationStatus.insecureContext:
      case LocationStatus.serviceDisabled:
      case LocationStatus.timedOut:
      case LocationStatus.failed:
        if (fromPermissionSheet) setState(() => _showPermission = false);
        setState(() {
          _bannerText = switch (result.status) {
            LocationStatus.insecureContext =>
              'Location needs HTTPS on web. Pick a locality manually.',
            LocationStatus.blockedByBrowser =>
              'Location blocked in browser. Pick a locality manually.',
            _ => "Couldn't get an accurate fix (±800 m). Try again or pick a locality.",
          };
        });
    }
  }

  /// Offer bubbles and the fix banner drawn over the map band — shared by
  /// the real-map branch and the design-mock branch so both stay in sync.
  List<Widget> _mapOverlays(double Function(double) u) {
    return <Widget>[
      // Low-accuracy / retry banner.
      if (_bannerText.isNotEmpty)
        Positioned(
          left: u(48),
          right: u(48),
          bottom: u(51),
          height: u(170),
          child: _FixBanner(
            text: _bannerText,
            onRetry: _busy ? null : () => _fetchLocation(),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: kCream,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: kWhite,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: true,
      ),
      child: Scaffold(
        backgroundColor: kCream,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final EdgeInsets insets = MediaQuery.paddingOf(context);
            final double scale = math.min(
              (constraints.maxWidth - insets.horizontal) / (_designWidth / 3),
              (constraints.maxHeight - insets.vertical) / (_designHeight / 3),
            );
            double u(double designPx) => designPx / 3 * scale;

            // Auto-zoom: as the radius slider grows, scale the map content
            // down so the full radius circle always fits inside the map
            // band. This "enlarges" the visible map area.
            final double radiusPx = u(510 * (_radiusKm / 2.0));
            final double mapScale = math.min(
              u(_designWidth) / (2 * radiusPx),
              u(_mapHeight) / (2 * radiusPx),
            );

            return ColoredBox(
              color: kCream,
              child: Padding(
                padding: insets,
                child: Center(
                  child: SizedBox(
                    width: u(_designWidth),
                    height: u(_designHeight),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // ---- Map band ----
                        Positioned(
                          left: 0,
                          top: 0,
                          width: u(_designWidth),
                          height: u(_mapHeight),
                          child: ClipRect(
                            // Real map: the map fits its own camera around the
                            // fix/radius, so the band is not scaled and the
                            // radius ring + user dot come from MapLibre
                            // GeoJSON layers (NearZoopMap).
                            // Design mock: the auto-zoom transform and the
                            // painted ring/dot keep the static artwork exact.
                            child: widget.useRealMap
                                ? Stack(
                                    children: [
                                      Positioned.fill(
                                        child: NearZoopMap(
                                          fix: _fix,
                                          radiusKm: _radiusKm,
                                        ),
                                      ),
                                      ..._mapOverlays(u),
                                    ],
                                  )
                                : Transform.scale(
                                    scale: mapScale,
                                    alignment: Alignment.topCenter,
                                    child: Stack(
                                      children: [
                                        Positioned.fill(
                                          child: Image.asset(
                                            'assets/images/location_map.png',
                                            fit: BoxFit.fill,
                                            isAntiAlias: true,
                                            filterQuality: FilterQuality.high,
                                          ),
                                        ),
                                        // Dynamic search-radius ring.
                                        Positioned.fill(
                                          child: AnimatedBuilder(
                                            animation: _pulseController,
                                            builder: (context, _) {
                                              return CustomPaint(
                                                painter: _RadiusRingPainter(
                                                  center: Offset(
                                                      u(608.5), u(443.5)),
                                                  radius: u(
                                                      510 * (_radiusKm / 2.0)),
                                                  stroke: u(9),
                                                  dash: u(25),
                                                  gap: u(20),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        // Pulsing user location dot.
                                        Positioned(
                                          left: u(608.5 - 44),
                                          top: u(443.5 - 44),
                                          width: u(88),
                                          height: u(88),
                                          child: AnimatedBuilder(
                                            animation: _pulseController,
                                            builder: (context, _) {
                                              final double glow = 1 +
                                                  _pulseController.value * 0.15;
                                              return Transform.scale(
                                                scale: glow,
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    color: kMapBlue.withValues(
                                                        alpha: 0.18),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Center(
                                                    child: Container(
                                                      width: u(64),
                                                      height: u(64),
                                                      decoration:
                                                          const BoxDecoration(
                                                        color: kWhite,
                                                        shape: BoxShape.circle,
                                                      ),
                                                      child: Center(
                                                        child: Container(
                                                          width: u(50),
                                                          height: u(50),
                                                          decoration:
                                                              const BoxDecoration(
                                                            color: kMapBlue,
                                                            shape:
                                                                BoxShape.circle,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        ..._mapOverlays(u),
                                      ],
                                    ),
                                  ),
                          ),
                        ),

                        // Divider.
                        Positioned(
                          left: 0,
                          top: u(900),
                          width: u(_designWidth),
                          height: u(6),
                          child: const ColoredBox(color: kInk),
                        ),

                        // ---- Form ----
                        Positioned(
                          left: u(62),
                          top: u(975),
                          child: Text(
                            'STEP 1 OF 1',
                            style: TextStyle(
                              fontFamily: 'IBMPlexMono',
                              fontWeight: FontWeight.w500,
                              fontSize: u(30),
                              letterSpacing: u(3),
                              color: kMuted,
                            ),
                          ),
                        ),
                        Positioned(
                          left: u(62),
                          top: u(1030),
                          child: Text(
                            'Where should we\nlook for offers?',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w900,
                              fontSize: u(94),
                              height: 1.08,
                              letterSpacing: u(-1.5),
                              color: kInk,
                            ),
                          ),
                        ),
                        Positioned(
                          left: u(62),
                          top: u(1270),
                          child: Text(
                            'We use your location only while the app is open.\n'
                            'Never in the background.',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w400,
                              fontSize: u(44),
                              height: 69 / 44,
                              color: kMuted,
                            ),
                          ),
                        ),

                        // Radius heading + live value.
                        Positioned(
                          left: u(62),
                          top: u(1485),
                          child: Text(
                            'Search radius',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w700,
                              fontSize: u(45),
                              color: kInk,
                            ),
                          ),
                        ),
                        Positioned(
                          right: u(63),
                          top: u(1462),
                          child: Text(
                            _radiusLabel,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w900,
                              fontSize: u(78),
                              letterSpacing: u(-2),
                              color: kInk,
                            ),
                          ),
                        ),

                        // Interactive sticker slider.
                        Positioned(
                          left: u(62),
                          top: u(1599),
                          width: u(1063),
                          height: u(96),
                          child: _RadiusSlider(
                            progress: (_radiusKm - _minKm) /
                                (_maxKm - _minKm),
                            onChanged: (double p) {
                              final double raw = _minKm + p * (_maxKm - _minKm);
                              final double km =
                                  (raw / _stepKm).round() * _stepKm;
                              final double snapped = math.min(
                                  _maxKm,
                                  math.max(_minKm, km));
                              if (snapped != _radiusKm) {
                                setState(() => _radiusKm = snapped);
                              }
                            },
                          ),
                        ),
                        Positioned(
                          left: u(62),
                          top: u(1700),
                          child: Text(
                            '0.5 KM',
                            style: TextStyle(
                              fontFamily: 'IBMPlexMono',
                              fontWeight: FontWeight.w500,
                              fontSize: u(30),
                              color: kMuted,
                            ),
                          ),
                        ),
                        Positioned(
                          right: u(63),
                          top: u(1700),
                          child: Text(
                            '10 KM',
                            style: TextStyle(
                              fontFamily: 'IBMPlexMono',
                              fontWeight: FontWeight.w500,
                              fontSize: u(30),
                              color: kMuted,
                            ),
                          ),
                        ),

                        // ---- Sticker CTAs ----
                        Positioned(
                          left: u(60),
                          top: u(2034),
                          child: TapFeedback.sticker(
                            onTap: () => setState(() => _showPermission = true),
                            child: _StickerButton(
                              width: u(1073),
                              height: u(161),
                              filled: true,
                              icon: _CrosshairIcon(size: u(48), color: kWhite),
                              label: 'Use my current location',
                              fontSize: u(48),
                              labelColor: kWhite,
                            ),
                          ),
                        ),
                        Positioned(
                          left: u(60),
                          top: u(2220),
                          child: TapFeedback.sticker(
                            onTap: () => setState(() => _showLocality = true),
                            child: _StickerButton(
                              width: u(1073),
                              height: u(161),
                              filled: false,
                              icon: _SearchIcon(size: u(46), color: kInk),
                              label: 'Choose a locality manually',
                              fontSize: u(48),
                              labelColor: kInk,
                            ),
                          ),
                        ),

                        // ---- Overlays ----
                        if (_showPermission)
                          _PermissionSheet(
                            u: u,
                            precise: _precise,
                            onPreciseChanged: (bool v) =>
                                setState(() => _precise = v),
                            onChoice: (String choice) {
                              setState(() => _showPermission = false);
                              if (choice == 'deny') {
                                setState(() => _bannerText =
                                    'Location access denied. Pick a locality manually.');
                              } else {
                                _fetchLocation(fromPermissionSheet: true);
                              }
                            },
                          ),
                        if (_showLocality)
                          _LocalitySheet(
                            u: u,
                            controller: _searchController,
                            query: _localityQuery,
                            localities: _filteredLocalities,
                            onQueryChanged: (String v) =>
                                setState(() => _localityQuery = v),
                            onSelect: (String name) {
                              setState(() {
                                _showLocality = false;
                                _searchController.clear();
                                _localityQuery = '';
                                _bannerText = '';
                                _confirmPlace = name;
                              });
                            },
                            onClose: () => setState(() => _showLocality = false),
                          ),
                        if (_confirmPlace != null)
                          _ConfirmSheet(
                            u: u,
                            place: _confirmPlace!,
                            radiusLabel: _radiusLabel,
                            onConfirm: () {
                              final String place = _confirmPlace!;
                              final double radius = _radiusKm;
                              setState(() {
                                _confirmPlace = null;
                                _bannerText = '';
                              });
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute<void>(
                                  builder: (_) => HomeScreen(
                                    locality: place,
                                    radiusKm: radius,
                                    fix: _fix,
                                  ),
                                ),
                              );
                            },
                            onSearchLocality: () {
                              setState(() {
                                _confirmPlace = null;
                                _showLocality = true;
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RadiusRingPainter extends CustomPainter {
  const _RadiusRingPainter({
    required this.center,
    required this.radius,
    required this.stroke,
    required this.dash,
    required this.gap,
  });

  final Offset center;
  final double radius;
  final double stroke;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = const Color(0xFFFF4B2B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    // Draw dashes around the circle by angle, in a coordinate system centered
    // at (0,0), then translate to center.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final double circumference = 2 * math.pi * radius;
    final double step = dash + gap;
    final int count = math.max(1, (circumference / step).round());
    final double stepAngle = 2 * math.pi / count;
    final double dashAngle = stepAngle * (dash / step);
    for (int i = 0; i < count; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        i * stepAngle,
        dashAngle,
        false,
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RadiusRingPainter old) =>
      old.center != center ||
      old.radius != radius ||
      old.stroke != stroke ||
      old.dash != dash ||
      old.gap != gap;
}

class _CrosshairIcon extends StatelessWidget {
  const _CrosshairIcon({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _CrosshairPainter(color),
    );
  }
}

class _CrosshairPainter extends CustomPainter {
  const _CrosshairPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.09
      ..strokeCap = StrokeCap.round;
    final Offset c = Offset(size.width / 2, size.height / 2);
    final double r = size.width * 0.27;
    canvas.drawCircle(c, r, paint);
    canvas.drawLine(c, c + Offset(0, -size.height * 0.47), paint);
    canvas.drawLine(c, c + Offset(0, size.height * 0.47), paint);
    canvas.drawLine(c, c + Offset(-size.width * 0.47, 0), paint);
    canvas.drawLine(c, c + Offset(size.width * 0.47, 0), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SearchIcon extends StatelessWidget {
  const _SearchIcon({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _SearchPainter(color),
    );
  }
}

class _SearchPainter extends CustomPainter {
  const _SearchPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.095
      ..strokeCap = StrokeCap.round;
    final Offset c = Offset(size.width * 0.42, size.height * 0.42);
    canvas.drawCircle(c, size.width * 0.28, paint);
    canvas.drawLine(
      c + Offset(size.width * 0.21, size.height * 0.21),
      Offset(size.width * 0.88, size.height * 0.88),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StickerButton extends StatelessWidget {
  const _StickerButton({
    required this.width,
    required this.height,
    required this.filled,
    required this.icon,
    required this.label,
    required this.fontSize,
    required this.labelColor,
  });

  final double width;
  final double height;
  final bool filled;
  final Widget icon;
  final String label;
  final double fontSize;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF1B1A17),
        borderRadius: BorderRadius.circular(height * 0.28),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: height * 0.038,
          top: height * 0.038,
          right: height * 0.075,
          bottom: height * 0.075,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: filled ? const Color(0xFFFF4B2B) : const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(height * 0.25),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              SizedBox(width: fontSize * 0.28),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: fontSize,
                  color: labelColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadiusSlider extends StatelessWidget {
  const _RadiusSlider({
    required this.progress,
    required this.onChanged,
  });

  final double progress;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (TapDownDetails d) => onChanged(d.localPosition.dx / context.size!.width),
      onPanUpdate: (DragUpdateDetails d) =>
          onChanged(d.localPosition.dx / context.size!.width),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double w = constraints.maxWidth;
          final double h = constraints.maxHeight;
          final double cy = h / 2;
          final double thumbD = h * 0.92;
          final double cx = w * progress.clamp(0.0, 1.0);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: cy - h * 0.1,
                width: w,
                height: h * 0.2,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    border: Border.all(
                      color: const Color(0xFF1B1A17),
                      width: h * 0.035,
                    ),
                    borderRadius: BorderRadius.circular(h * 0.1),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: cy - h * 0.08,
                width: cx,
                height: h * 0.16,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF4B2B),
                    borderRadius: BorderRadius.circular(h * 0.08),
                  ),
                ),
              ),
              Positioned(
                left: cx - thumbD / 2 + h * 0.03,
                top: cy - thumbD / 2 + h * 0.05,
                width: thumbD,
                height: thumbD,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1A17),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Positioned(
                left: cx - thumbD / 2,
                top: cy - thumbD / 2,
                width: thumbD,
                height: thumbD,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    border: Border.all(
                      color: const Color(0xFF1B1A17),
                      width: h * 0.04,
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FixBanner extends StatelessWidget {
  const _FixBanner({
    required this.text,
    required this.onRetry,
  });

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        border: Border.all(color: const Color(0xFF1B1A17), width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      child: Row(
        children: [
          const _CrosshairIcon(size: 19, color: Color(0xFF1B1A17)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                fontSize: 12.5,
                height: 1.2,
                color: Color(0xFF1B1A17),
              ),
            ),
          ),
          const SizedBox(width: 9),
          TapFeedback.link(
            onTap: onRetry,
            child: const Text(
              'Retry.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                decoration: TextDecoration.underline,
                color: Color(0xFF1B1A17),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionSheet extends StatelessWidget {
  const _PermissionSheet({
    required this.u,
    required this.precise,
    required this.onPreciseChanged,
    required this.onChoice,
  });

  final double Function(double) u;
  final bool precise;
  final ValueChanged<bool> onPreciseChanged;
  final ValueChanged<String> onChoice;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Container(
        color: const Color(0x991B1A17),
        alignment: Alignment.bottomCenter,
        padding: EdgeInsets.only(
          left: u(42),
          right: u(42),
          bottom: u(43),
        ),
        child: Container(
          height: u(1277),
          padding: EdgeInsets.symmetric(horizontal: u(60)),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFD),
            borderRadius: BorderRadius.circular(u(72)),
          ),
          child: Column(
            children: [
              SizedBox(height: u(80)),
              Icon(
                Icons.location_on_outlined,
                size: u(70),
                color: const Color(0xFF1A73E8),
              ),
              SizedBox(height: u(40)),
              Text(
                'Allow NearZoop to access this\ndevice’s location?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                  fontSize: u(62),
                  height: 1.2,
                  color: const Color(0xFF1B1A17),
                ),
              ),
              SizedBox(height: u(55)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TapFeedback.pill(
                    onTap: () => onPreciseChanged(true),
                    child: Container(
                      width: u(290),
                      height: u(215),
                      decoration: BoxDecoration(
                        color: precise
                            ? const Color(0xFFD3E3FD)
                            : const Color(0xFFE9EEF6),
                        border: Border.all(
                          color: precise
                              ? const Color(0xFF1A73E8)
                              : Colors.transparent,
                          width: u(6),
                        ),
                        borderRadius: BorderRadius.circular(u(36)),
                      ),
                    ),
                  ),
                  TapFeedback.pill(
                    onTap: () => onPreciseChanged(false),
                    child: Container(
                      width: u(290),
                      height: u(215),
                      decoration: BoxDecoration(
                        color: !precise
                            ? const Color(0xFFD3E3FD)
                            : const Color(0xFFE9EEF6),
                        border: Border.all(
                          color: !precise
                              ? const Color(0xFF1A73E8)
                              : Colors.transparent,
                          width: u(6),
                        ),
                        borderRadius: BorderRadius.circular(u(36)),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: u(24)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  SizedBox(
                    width: u(290),
                    child: Text(
                      'Precise',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: u(46),
                        color: const Color(0xFF1B1A17),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: u(290),
                    child: Text(
                      'Approximate',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: u(46),
                        color: const Color(0xFF1B1A17),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: u(50)),
              for (final MapEntry<String, String> option in const <String, String>{
                'while': 'While using the app',
                'once': 'Only this time',
                'deny': 'Don’t allow',
              }.entries)
                Padding(
                  padding: EdgeInsets.only(bottom: u(22)),
                  child: TapFeedback.link(
                    onTap: () => onChoice(option.key),
                    child: Container(
                      width: double.infinity,
                      height: u(143),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: option.key == 'while'
                            ? const Color(0xFFD3E3FD)
                            : const Color(0xFFE9EEF6),
                        borderRadius: BorderRadius.circular(u(72)),
                      ),
                      child: Text(
                        option.value,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                          fontSize: u(50),
                          color: const Color(0xFF0D0D0B),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocalitySheet extends StatelessWidget {
  const _LocalitySheet({
    required this.u,
    required this.controller,
    required this.query,
    required this.localities,
    required this.onQueryChanged,
    required this.onSelect,
    required this.onClose,
  });

  final double Function(double) u;
  final TextEditingController controller;
  final String query;
  final List<String> localities;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String> onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Container(
        color: const Color(0x991B1A17),
        alignment: Alignment.bottomCenter,
        child: Container(
          height: u(1250),
          padding: EdgeInsets.all(u(56)),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF4E0),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(u(60)),
              topRight: Radius.circular(u(60)),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose a locality',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: u(68),
                        color: const Color(0xFF1B1A17),
                      ),
                    ),
                  ),
                  TapFeedback.pill(
                    onTap: onClose,
                    child: Padding(
                      padding: EdgeInsets.all(u(18)),
                      child: Icon(
                        Icons.close,
                        size: u(50),
                        color: const Color(0xFF1B1A17),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: u(40)),
              Container(
                height: u(130),
                padding: EdgeInsets.symmetric(horizontal: u(32)),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  border: Border.all(
                      color: const Color(0xFF1B1A17), width: u(5)),
                  borderRadius: BorderRadius.circular(u(28)),
                ),
                child: Row(
                  children: [
                    const _SearchIcon(
                        size: 22, color: Color(0xFF6A6152)),
                    SizedBox(width: u(20)),
                    Expanded(
                      child: TextField(
                        controller: controller,
                        onChanged: onQueryChanged,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w600,
                          fontSize: u(46),
                          color: const Color(0xFF1B1A17),
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Search your para or locality',
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: u(36)),
              Expanded(
                child: ListView(
                  children: [
                    for (final String name in localities)
                      TapFeedback.link(
                        onTap: () => onSelect(name),
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: u(28)),
                          child: Row(
                            children: [
                              Icon(
                                Icons.place_outlined,
                                size: u(46),
                                color: const Color(0xFFFF4B2B),
                              ),
                              SizedBox(width: u(22)),
                              Text(
                                name,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.w700,
                                  fontSize: u(48),
                                  color: const Color(0xFF1B1A17),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (query.trim().isNotEmpty &&
                        !localities.any((String n) =>
                            n.toLowerCase() == query.trim().toLowerCase()))
                      TapFeedback.link(
                        onTap: () => onSelect(query.trim()),
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: u(28)),
                          child: Row(
                            children: [
                              Icon(
                                Icons.search,
                                size: u(46),
                                color: const Color(0xFF1B1A17),
                              ),
                              SizedBox(width: u(22)),
                              Text(
                                'Use "${query.trim()}"',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.w700,
                                  fontSize: u(48),
                                  color: const Color(0xFF1B1A17),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.u,
    required this.place,
    required this.radiusLabel,
    required this.onConfirm,
    required this.onSearchLocality,
  });

  final double Function(double) u;
  final String place;
  final String radiusLabel;
  final VoidCallback onConfirm;
  final VoidCallback onSearchLocality;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Container(
        color: const Color(0x991B1A17),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: u(60)),
        child: Container(
          padding: EdgeInsets.all(u(56)),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            border: Border.all(color: const Color(0xFF1B1A17), width: u(6)),
            borderRadius: BorderRadius.circular(u(44)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Is this right?',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: u(72),
                  color: const Color(0xFF1B1A17),
                ),
              ),
              SizedBox(height: u(24)),
              Text(
                'We found you near $place · $radiusLabel. Offers come from this area.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w400,
                  fontSize: u(46),
                  height: 1.35,
                  color: const Color(0xFF6A6152),
                ),
              ),
              SizedBox(height: u(50)),
              TapFeedback.sticker(
                onTap: onConfirm,
                child: _StickerButton(
                  width: double.infinity,
                  height: u(150),
                  filled: true,
                  icon: const SizedBox.shrink(),
                  label: 'Yes — use this',
                  fontSize: u(50),
                  labelColor: const Color(0xFFFFFFFF),
                ),
              ),
              SizedBox(height: u(24)),
              TapFeedback.sticker(
                onTap: onSearchLocality,
                child: _StickerButton(
                  width: double.infinity,
                  height: u(150),
                  filled: false,
                  icon: const SizedBox.shrink(),
                  label: 'Search locality',
                  fontSize: u(50),
                  labelColor: const Color(0xFF1B1A17),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
