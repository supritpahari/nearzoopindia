import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'location_service.dart';
import 'home_screen.dart';
import 'src/locality_search.dart';
import 'widgets/app_motion.dart';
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
    this.initialFix,
    this.initialRadiusKm = 2.0,
    this.localitySearcher,
  });

  final bool animateMapPulse;
  final String initialBanner;
  final bool useRealMap;

  /// Overrides the Nominatim locality search (widget tests inject a fake).
  final LocalitySearcher? localitySearcher;

  /// Coordinates found earlier (e.g. by the splash screen). When given,
  /// the map opens there with the blue dot + radius circle, instead of
  /// waiting for a fresh fix from "Use my current location".
  final LatLng? initialFix;

  /// Search radius the map/matched offers should start from.
  final double initialRadiusKm;

  @override
  State<LocationSelectionScreen> createState() =>
      _LocationSelectionScreenState();
}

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

  late double _radiusKm;
  LatLng? _fix;
  late String _bannerText;
  bool _busy = false;

  // Overlays
  bool _showLocality = false;
  String? _confirmPlace;

  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _radiusKm = widget.initialRadiusKm;
    _fix = widget.initialFix;
    _bannerText = widget.initialBanner;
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
    _pulseController.dispose();
    super.dispose();
  }

  String get _radiusLabel =>
      '${(_radiusKm % 1 == 0 ? _radiusKm.toStringAsFixed(0) : _radiusKm.toStringAsFixed(1))} km';

  /// "Use my current location" goes straight to a fresh fix — no
  /// permission bottom sheet (the OS prompt handles permission).
  Future<void> _fetchLocation() async {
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
                                        // Non-interactable backdrop: the
                                        // dot/circle show the fix, but the
                                        // user can't pan/zoom it away.
                                        child: NearZoopMap(
                                          fix: _fix,
                                          radiusKm: _radiusKm,
                                          interactive: false,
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
                                                    u(608.5),
                                                    u(443.5),
                                                  ),
                                                  radius: u(
                                                    510 * (_radiusKm / 2.0),
                                                  ),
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
                                              final double glow =
                                                  1 +
                                                  _pulseController.value * 0.15;
                                              return Transform.scale(
                                                scale: glow,
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    color: kMapBlue.withValues(
                                                      alpha: 0.18,
                                                    ),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Center(
                                                    child: Container(
                                                      width: u(64),
                                                      height: u(64),
                                                      decoration:
                                                          const BoxDecoration(
                                                            color: kWhite,
                                                            shape:
                                                                BoxShape.circle,
                                                          ),
                                                      child: Center(
                                                        child: Container(
                                                          width: u(50),
                                                          height: u(50),
                                                          decoration:
                                                              const BoxDecoration(
                                                                color: kMapBlue,
                                                                shape: BoxShape
                                                                    .circle,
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
                            progress: (_radiusKm - _minKm) / (_maxKm - _minKm),
                            onChanged: (double p) {
                              final double raw = _minKm + p * (_maxKm - _minKm);
                              final double km =
                                  (raw / _stepKm).round() * _stepKm;
                              final double snapped = math.min(
                                _maxKm,
                                math.max(_minKm, km),
                              );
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
                            onTap: () => _fetchLocation(),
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
                        if (_showLocality)
                          _LocalitySheet(
                            u: u,
                            searcher:
                                widget.localitySearcher ?? searchLocalities,
                            onSelect: (LocalityHit hit) {
                              setState(() {
                                _showLocality = false;
                                _bannerText = '';
                                // The picked locality becomes the fix, so
                                // the map dot/circle move to it.
                                _fix = LatLng(hit.lat, hit.lng);
                                _confirmPlace = hit.primary;
                              });
                            },
                            onClose: () =>
                                setState(() => _showLocality = false),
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
                                    useRealMap: widget.useRealMap,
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
    return CustomPaint(size: Size(size, size), painter: _SearchPainter(color));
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
  const _RadiusSlider({required this.progress, required this.onChanged});

  final double progress;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (TapDownDetails d) =>
          onChanged(d.localPosition.dx / context.size!.width),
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
  const _FixBanner({required this.text, required this.onRetry});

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

enum _LocalityStatus { idle, searching, error }

/// Manual locality picker — a proper bottom sheet over Nominatim
/// (OpenStreetMap, keyless), mirroring the web's picker in
/// `Locate.tsx`: ≥3 chars, 650 ms debounce, latest response wins,
/// "Searching…" / "Search failed — check your connection." /
/// "No matches. Try a nearby town or a PIN code." states, results
/// with a bold primary + muted secondary, and the OSM fine print.
/// Picking a hit hands its coordinates to the parent (map fix).
class _LocalitySheet extends StatefulWidget {
  const _LocalitySheet({
    required this.u,
    required this.searcher,
    required this.onSelect,
    required this.onClose,
  });

  final double Function(double) u;
  final LocalitySearcher searcher;
  final ValueChanged<LocalityHit> onSelect;
  final VoidCallback onClose;

  @override
  State<_LocalitySheet> createState() => _LocalitySheetState();
}

class _LocalitySheetState extends State<_LocalitySheet> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  int _seq = 0;
  _LocalityStatus _status = _LocalityStatus.idle;
  // null = nothing searched yet; [] = searched, found nothing.
  List<LocalityHit>? _results;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _applyQuery(String value) {
    final String q = value.trim();
    if (q.length < 3) {
      _debounce?.cancel();
      setState(() {
        _results = null;
        _status = _LocalityStatus.idle;
      });
      return;
    }
    setState(() => _status = _LocalityStatus.searching);
    final int seq = ++_seq;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 650), () async {
      try {
        final List<LocalityHit> hits = await widget.searcher(q);
        if (!mounted || seq != _seq) return;
        setState(() {
          _results = hits;
          _status = _LocalityStatus.idle;
        });
      } catch (_) {
        if (!mounted || seq != _seq) return;
        setState(() => _status = _LocalityStatus.error);
      }
    });
  }

  void _clear() {
    _controller.clear();
    _applyQuery('');
  }

  @override
  Widget build(BuildContext context) {
    final double Function(double) u = widget.u;
    final String query = _controller.text;
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onClose,
        child: Container(
          color: const Color(0x991B1A17),
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            onTap: () {},
            child: SheetSlideIn(
              child: Container(
                height: u(1380),
                padding: EdgeInsets.fromLTRB(u(56), u(28), u(56), u(44)),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E0),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(u(56)),
                    topRight: Radius.circular(u(56)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag handle.
                    Center(
                      child: Container(
                        width: u(120),
                        height: u(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD8CDB4),
                          borderRadius: BorderRadius.circular(u(7)),
                        ),
                      ),
                    ),
                    SizedBox(height: u(36)),
                    Row(
                      children: [
                        TapFeedback.pill(
                          onTap: widget.onClose,
                          child: Container(
                            width: u(84),
                            height: u(84),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFFFF),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF1B1A17),
                                width: u(5),
                              ),
                            ),
                            child: Icon(
                              Icons.arrow_back_ios_new,
                              size: u(40),
                              color: const Color(0xFF1B1A17),
                            ),
                          ),
                        ),
                        SizedBox(width: u(28)),
                        Text(
                          'Choose a locality',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w900,
                            fontSize: u(68),
                            color: const Color(0xFF1B1A17),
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
                          color: const Color(0xFF1B1A17),
                          width: u(5),
                        ),
                        borderRadius: BorderRadius.circular(u(28)),
                      ),
                      child: Row(
                        children: [
                          _SearchIcon(
                            size: u(46),
                            color: const Color(0xFF6A6152),
                          ),
                          SizedBox(width: u(20)),
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              onChanged: _applyQuery,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w600,
                                fontSize: u(46),
                                color: const Color(0xFF1B1A17),
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Locality, city or PIN code',
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          if (query.isNotEmpty)
                            TapFeedback.pill(
                              onTap: _clear,
                              child: Padding(
                                padding: EdgeInsets.all(u(10)),
                                child: Icon(
                                  Icons.close,
                                  size: u(40),
                                  color: const Color(0xFF6A6152),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(height: u(28)),
                    Expanded(
                      child: ListView(
                        children: [
                          if (_status == _LocalityStatus.searching)
                            _statusLine(u, 'Searching…'),
                          if (_status == _LocalityStatus.error)
                            _statusLine(
                              u,
                              'Search failed — check your connection.',
                            ),
                          if (_status == _LocalityStatus.idle &&
                              _results != null &&
                              _results!.isEmpty)
                            _statusLine(
                              u,
                              'No matches. Try a nearby town or a PIN code.',
                            ),
                          if (_results != null)
                            for (final LocalityHit hit in _results!)
                              TapFeedback.link(
                                onTap: () => widget.onSelect(hit),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    vertical: u(26),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.place_outlined,
                                        size: u(46),
                                        color: const Color(0xFFFF4B2B),
                                      ),
                                      SizedBox(width: u(22)),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              hit.primary,
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontWeight: FontWeight.w700,
                                                fontSize: u(48),
                                                color: const Color(0xFF1B1A17),
                                              ),
                                            ),
                                            if (hit.secondary.isNotEmpty)
                                              Text(
                                                hit.secondary,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontWeight: FontWeight.w400,
                                                  fontSize: u(38),
                                                  height: 1.3,
                                                  color: const Color(
                                                    0xFF6A6152,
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
                        ],
                      ),
                    ),
                    SizedBox(height: u(24)),
                    Text(
                      'Place data © OpenStreetMap contributors.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w400,
                        fontSize: u(36),
                        color: const Color(0xFF6A6152),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusLine(double Function(double) u, String text) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: u(28)),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w500,
          fontSize: u(42),
          color: const Color(0xFF6A6152),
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
        child: SheetSlideIn(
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
      ),
    );
  }
}
