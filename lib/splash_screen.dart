import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'location_selection_screen.dart';
import 'location_service.dart';
import 'onboarding_screen.dart';
import 'src/location_setup_store.dart';
import 'widgets/tap_feedback.dart';

typedef LocationResolver = Future<LocationResult> Function();

/// Splash screen for NearZoop, recreated from "1 _ Splash _ Init".
///
/// Layout (orange area only — the phone frame / status bar in the design
/// image is NOT reproduced):
///  - Full-bleed signal orange (#FF4B2B) edge-to-edge, behind the real
///    system bars (transparent bars, white icons).
///  - Logo tile + "Near / Zoop" + "Offers in your locality, right now." sit in
///    the middle band, left-aligned.
///  - Bottom status strip: a spinning arc that morphs into a tick, with
///    mono uppercase text:
///      restoring  -> "RESTORING `<PLACE>` · 2 KM"
///      found      -> "LOCATION FOUND: `<PLACE>` · 2 KM" (then advances)
///      blocked    -> the reason, tappable to retry
///
/// Geometry is expressed in the design's 1188 x 2436 canvas (396 x 812 dp
/// at 3x) and scaled uniformly so it fills any screen without distortion.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    LocationResolver? locationResolver,
    this.place,
    this.radiusKm = 2,
    this.useRealMap = true,
  }) : locationResolver = locationResolver ?? resolveCurrentLocation;

  final LocationResolver locationResolver;

  /// Optional previously saved locality (e.g. restored on app relaunch).
  /// When given, the strip reads "RESTORING `<place>` · `<radius>`" while the
  /// fresh fix resolves; otherwise it reads "FINDING YOUR LOCATION…".
  final String? place;

  /// Search radius shown in the status strip. Defaults to the design's 2 km.
  final double radiusKm;

  /// False renders static design-map artwork instead of the real map
  /// (widget tests, which inject a fake resolver and land on Home).
  final bool useRealMap;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

enum _Status { restoring, found, blocked }

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const Color kSignalOrange = Color(0xFFFF4B2B);
  static const Color kWhite = Color(0xFFFFFFFF);
  static const Color kSoftWhite = Color(0xFFFFE4DF);

  // Design canvas the mock was measured from (396 x 812 dp at 3x).
  static const double _designWidth = 1188;
  static const double _designHeight = 2436;

  late final AnimationController _spinnerController;
  late final AnimationController _morphController;
  Timer? _advanceTimer;

  _Status _status = _Status.restoring;
  String _place = '';

  /// Coordinates from the successful fix — carried through onboarding so
  /// the location-selection map opens on the real location.
  LatLng? _fix;
  String _blockedMessage = 'LOCATION ACCESS NEEDED · TAP TO RETRY';
  int _blockedAttempts = 0;

  /// After this many straight denials the strip becomes a manual-pick
  /// escape instead of an unbreakable retry loop.
  static const int _maxBlockedAttempts = 2;

  @override
  void initState() {
    super.initState();
    _spinnerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat();
    _morphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _place = (widget.place ?? '').trim();
    _requestLocation();
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    _spinnerController.dispose();
    _morphController.dispose();
    super.dispose();
  }

  String get _radiusLabel {
    final double km = widget.radiusKm;
    final String value = km % 1 == 0
        ? km.toStringAsFixed(0)
        : km.toStringAsFixed(1);
    return '$value KM';
  }

  /// Blocked-strip tap: retry normally, but once attempts are exhausted
  /// send the user to the manual locality picker so a permanent denial
  /// can never trap them on this screen.
  void _onBlockedTap() {
    if (_blockedAttempts >= _maxBlockedAttempts) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              LocationSelectionScreen(useRealMap: widget.useRealMap),
        ),
      );
      return;
    }
    _requestLocation();
  }

  Future<void> _requestLocation() async {
    if (!mounted) return;
    if (_status == _Status.blocked) {
      setState(() => _status = _Status.restoring);
      _spinnerController.repeat();
    }

    LocationResult result;
    try {
      result = await widget.locationResolver();
    } catch (_) {
      result = const LocationResult(LocationStatus.failed, null);
    }
    if (!mounted) return;

    switch (result.status) {
      case LocationStatus.found:
        setState(() {
          final String found = (result.place ?? '').trim();
          _place = found.isEmpty ? _place : found;
          _status = _Status.found;
          if (result.lat != null && result.lng != null) {
            _fix = LatLng(result.lat!, result.lng!);
          }
        });
        _blockedAttempts = 0;
        _spinnerController.stop();
        _morphController.forward(from: 0);
        // Let the tick + "LOCATION FOUND" register before advancing.
        _advanceTimer?.cancel();
        _advanceTimer = Timer(const Duration(milliseconds: 1000), () async {
          if (!mounted) return;
          final NavigatorState navigator = Navigator.of(context);
          // Location setup shows only on the first opening: returning
          // users with a saved setup go straight to Home (fresh fix
          // preferred, saved fix as fallback).
          final SavedLocationSetup? setup = await loadSavedLocationSetup();
          if (setup != null) {
            if (!mounted) return;
            navigator.pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => HomeScreen(
                  locality: setup.locality.isNotEmpty ? setup.locality : _place,
                  radiusKm: setup.radiusKm,
                  fix: _fix ?? setup.fix,
                  useRealMap: widget.useRealMap,
                ),
              ),
            );
            return;
          }
          if (!mounted) return;
          // Welcome screens show only once: returning users go straight
          // to location selection (still carrying the fresh fix).
          if (await hasSeenOnboarding()) {
            if (!mounted) return;
            navigator.pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => LocationSelectionScreen(
                  initialFix: _fix,
                  initialRadiusKm: widget.radiusKm,
                  useRealMap: widget.useRealMap,
                ),
              ),
            );
            return;
          }
          if (!mounted) return;
          navigator.pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => OnboardingScreen(
                initialFix: _fix,
                initialRadiusKm: widget.radiusKm,
                onFinish: () {
                  navigator.pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => LocationSelectionScreen(
                        initialFix: _fix,
                        initialRadiusKm: widget.radiusKm,
                        useRealMap: widget.useRealMap,
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        });
      case LocationStatus.permissionDenied:
      case LocationStatus.serviceDisabled:
      case LocationStatus.insecureContext:
      case LocationStatus.blockedByBrowser:
      case LocationStatus.timedOut:
      case LocationStatus.failed:
        setState(() {
          _blockedMessage = switch (result.status) {
            LocationStatus.serviceDisabled =>
              'LOCATION SERVICES OFF · TAP TO RETRY',
            LocationStatus.insecureContext => 'LOCATION NEEDS HTTPS ON WEB',
            LocationStatus.blockedByBrowser =>
              'LOCATION BLOCKED BY BROWSER · ALLOW SITE ACCESS',
            LocationStatus.timedOut =>
              'LOCATION TAKING TOO LONG · TAP TO RETRY',
            LocationStatus.failed => 'LOCATION UNAVAILABLE · TAP TO RETRY',
            _ => 'LOCATION ACCESS NEEDED · TAP TO RETRY',
          };
          _status = _Status.blocked;
          _blockedAttempts++;
          if (_blockedAttempts >= _maxBlockedAttempts) {
            _blockedMessage = 'TAP TO PICK YOUR AREA MANUALLY';
          }
        });
        _spinnerController.stop();
    }
  }

  String get _statusText {
    switch (_status) {
      case _Status.restoring:
        return _place.isEmpty
            ? 'FINDING YOUR LOCATION…'
            : 'RESTORING ${_place.toUpperCase()} · $_radiusLabel';
      case _Status.found:
        final String place = _place.isEmpty ? 'NEAR YOU' : _place.toUpperCase();
        return 'LOCATION FOUND: $place · $_radiusLabel';
      case _Status.blocked:
        return _blockedMessage;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Orange runs edge-to-edge behind the real system bars; white icons
    // stay legible on it. No status bar is drawn by this screen itself.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: kSignalOrange,
        body: ColoredBox(
          color: kSignalOrange,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Uniform scale from the 396 x 812 design canvas. Using
              // "cover" (max) keeps the composition anchored and fills
              // taller/shorter screens without letterboxing orange.
              final double scale = math.max(
                constraints.maxWidth / (_designWidth / 3),
                constraints.maxHeight / (_designHeight / 3),
              );
              double u(double designPx) => designPx / 3 * scale;

              final double frameWidth = u(_designWidth);
              final double frameHeight = u(_designHeight);

              return Stack(
                children: [
                  Center(
                    child: SizedBox(
                      width: frameWidth,
                      height: frameHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Logo tile: black rounded tile, golden print,
                          // slightly off-register. The PNG already carries
                          // its transparent padding, so it is sized to the
                          // tile's measured artwork box.
                          Positioned(
                            left: u(66),
                            top: u(633),
                            width: u(320),
                            height: u(332),
                            child: Image.asset(
                              'assets/images/nearzoop_logo.png',
                              fit: BoxFit.fill,
                              isAntiAlias: true,
                              filterQuality: FilterQuality.high,
                            ),
                          ),

                          // Near / Zoop display lockup.
                          Positioned(
                            left: u(86),
                            top: u(1029),
                            child: Text(
                              'Near\nZoop',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w900,
                                fontSize: u(172),
                                height: 195 / 172,
                                letterSpacing: u(-2.5),
                                color: kWhite,
                              ),
                            ),
                          ),

                          // Tagline.
                          Positioned(
                            left: u(85),
                            top: u(1443),
                            child: Text(
                              'Offers in your locality, right now.',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w700,
                                fontSize: u(51),
                                height: 1.2,
                                letterSpacing: u(-0.9),
                                color: kSoftWhite,
                              ),
                            ),
                          ),

                          // Bottom status strip: spinner morphs into a tick.
                          Positioned(
                            left: u(66),
                            top: u(2242),
                            width: u(1080),
                            height: u(130),
                            // Clickable in the blocked state (retry /
                            // manual pick), but with no press animation:
                            // the strip must stay perfectly still.
                            child: TapFeedback.link(
                              animate: false,
                              onTap: _status == _Status.blocked
                                  ? _onBlockedTap
                                  : null,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned(
                                    left: u(16),
                                    top: u(23),
                                    width: u(91.5),
                                    height: u(91.5),
                                    // Errors: the frozen spinner fades
                                    // and shrinks away (reversed smoothly
                                    // on retry, when it fades back in
                                    // already spinning).
                                    child: AnimatedOpacity(
                                      opacity: _status == _Status.blocked
                                          ? 0.0
                                          : 1.0,
                                      duration: const Duration(
                                        milliseconds: 250,
                                      ),
                                      curve: Curves.easeOut,
                                      child: AnimatedScale(
                                        scale: _status == _Status.blocked
                                            ? 0.5
                                            : 1.0,
                                        duration: const Duration(
                                          milliseconds: 250,
                                        ),
                                        curve: Curves.easeOut,
                                        child: AnimatedBuilder(
                                          animation: Listenable.merge(
                                            <Listenable>[
                                              _spinnerController,
                                              _morphController,
                                            ],
                                          ),
                                          builder: (context, child) {
                                            return CustomPaint(
                                              painter: _StatusIconPainter(
                                                spin:
                                                    0.26 +
                                                    _spinnerController.value *
                                                        2 *
                                                        math.pi,
                                                morph: _morphController.value,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Text slides left into the icon's
                                  // place when blocked, and back right
                                  // when retrying/restoring.
                                  AnimatedPositioned(
                                    duration: const Duration(milliseconds: 250),
                                    curve: Curves.easeOutCubic,
                                    left: _status == _Status.blocked
                                        ? u(16)
                                        : u(136),
                                    top: u(44),
                                    width: u(930),
                                    child: Text(
                                      _statusText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'IBMPlexMono',
                                        fontWeight: FontWeight.w500,
                                        fontSize: u(32),
                                        letterSpacing: u(2.08),
                                        color: kSoftWhite,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Draws the 76/24 loading arc and morphs it into a tick mark.
///
/// In 32x32 emblem space: arc radius 13.2, stroke 2.5, round caps;
/// tick runs from (9.5, 16.2) to (14, 20.8) to (23, 11.2).
class _StatusIconPainter extends CustomPainter {
  _StatusIconPainter({required this.spin, required this.morph});

  final double spin;
  final double morph;

  @override
  void paint(Canvas canvas, Size size) {
    final double d = size.shortestSide;
    final double k = d / 32;
    final Offset center = Offset(d / 2, d / 2);

    // Phase 1: the 76% arc closes into a full ring.
    // Phase 2: the ring fades away as the tick draws in.
    final double close = clamp01(morph / 0.45);
    final double tickProgress = clamp01((morph - 0.35) / 0.65);
    final double ringOpacity = 1 - clamp01((morph - 0.45) / 0.55);

    if (ringOpacity > 0.01) {
      final Paint ringPaint = Paint()
        ..color = Colors.white.withValues(alpha: ringOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * k
        ..strokeCap = StrokeCap.round;
      final double sweep = (0.76 + 0.24 * close) * 2 * math.pi;
      final double start = spin + (-math.pi / 2 - spin) * close;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 13.2 * k),
        start,
        sweep,
        false,
        ringPaint,
      );
    }

    if (tickProgress > 0) {
      final Offset a = Offset(9.5 * k, 16.2 * k);
      final Offset b = Offset(14 * k, 20.8 * k);
      final Offset c = Offset(23 * k, 11.2 * k);
      final double ab = (b - a).distance;
      final double bc = (c - b).distance;
      final double travel = tickProgress * (ab + bc);

      final Paint tickPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8 * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      if (travel <= ab) {
        canvas.drawLine(a, a + (b - a) * (travel / ab), tickPaint);
      } else {
        canvas.drawLine(a, b, tickPaint);
        canvas.drawLine(b, b + (c - b) * ((travel - ab) / bc), tickPaint);
      }
    }
  }

  static double clamp01(double value) => value.clamp(0.0, 1.0);

  @override
  bool shouldRepaint(covariant _StatusIconPainter oldDelegate) =>
      oldDelegate.spin != spin || oldDelegate.morph != morph;
}
