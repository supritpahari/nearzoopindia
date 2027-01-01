import 'src/analytics.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widgets/tap_feedback.dart';

import 'location_selection_screen.dart';

/// Persisted flag: true once the welcome (onboarding) screens have been
/// shown. Splash checks it and skips onboarding on later launches.
const String kOnboardingSeenKey = 'nz.onboarding_seen';

Future<bool> hasSeenOnboarding() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kOnboardingSeenKey) ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> markOnboardingSeen() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kOnboardingSeenKey, true);
  } catch (_) {
    // No persistence available (e.g. tests without the plugin) — the
    // onboarding screens simply show again next launch.
  }
}

/// Three-page onboarding pager shown after the splash screen resolves location.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.initialPage = 0,
    this.onFinish,
    this.initialFix,
    this.initialRadiusKm = 2.0,
  });

  final int initialPage;
  final VoidCallback? onFinish;

  /// Fix found before onboarding (e.g. by splash) — forwarded to the
  /// location-selection map so it opens on the real location.
  final LatLng? initialFix;
  final double initialRadiusKm;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingPage {
  const _OnboardingPage({
    required this.art,
    required this.headline,
    required this.body,
    required this.cta,
  });

  final String art;
  final String headline;
  final String body;
  final String cta;
}

const List<_OnboardingPage> _pages = <_OnboardingPage>[
  _OnboardingPage(
    art: 'assets/images/onboarding_1.png',
    headline: 'Deals\non your\nlocality.',
    body:
        'Live offers from shops around you — phuchka\n'
        'stalls, saree ghars, mobile shops — updated by\n'
        'the shops themselves.',
    cta: 'Next',
  ),
  _OnboardingPage(
    art: 'assets/images/onboarding_2.png',
    headline: 'Closer\nmeans\nbetter.',
    body:
        'Share your location anytime, even when the\n'
        'app is closed, to see what’s nearest. Prefer\n'
        'not to? Pick a locality by hand — it still works.',
    cta: 'Next',
  ),
  _OnboardingPage(
    art: 'assets/images/onboarding_3.png',
    headline: 'Walk in.\nShow.\nSave.',
    body:
        'Each offer says exactly how to redeem it: show\n'
        'the screen, mention a code, or claim a coupon.\n'
        'The shop’s terms always apply.',
    cta: 'Find offers',
  ),
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const Color kCream = Color(0xFFFFF4E0);
  static const Color kInk = Color(0xFF1B1A17);
  static const Color kMuted = Color(0xFF6A6152);
  static const Color kDot = Color(0xFFA69C8A);
  static const Color kOrange = Color(0xFFFF4B2B);
  static const Color kWhite = Color(0xFFFFFFFF);

  // Cream content area of the design frame, in design pixels (3x).
  static const double _designWidth = 1188;
  static const double _designHeight = 2436;

  late final PageController _controller = PageController(
    initialPage: widget.initialPage,
  );
  late int _index;

  @override
  void initState() {
    super.initState();
    trackScreen('onboarding');
    _index = widget.initialPage;
    // Shown once = seen forever: record it as soon as the welcome
    // screens appear, so later launches skip straight past them
    // (even if the app was killed mid-onboarding).
    unawaited(markOnboardingSeen());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Leaves onboarding. Splash supplies [OnboardingScreen.onFinish]; when
  /// it is absent (e.g. the screen is shown standalone) we still advance to
  /// location selection instead of dead-ending the flow.
  void _finish() {
    unawaited(markOnboardingSeen());
    if (widget.onFinish != null) {
      widget.onFinish!.call();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => LocationSelectionScreen(
          initialFix: widget.initialFix,
          initialRadiusKm: widget.initialRadiusKm,
        ),
      ),
    );
  }

  void _next() {
    if (_index < _pages.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    } else {
      _finish();
    }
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
                        // Swipeable page content.
                        Positioned(
                          left: 0,
                          top: 0,
                          width: u(_designWidth),
                          height: u(_designHeight),
                          child: PageView.builder(
                            controller: _controller,
                            onPageChanged: (int value) {
                              setState(() => _index = value);
                            },
                            itemCount: _pages.length,
                            itemBuilder: (context, index) {
                              final _OnboardingPage page = _pages[index];
                              return Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned(
                                    left: u(26),
                                    top: u(196),
                                    width: u(1140),
                                    height: u(820),
                                    child: Image.asset(
                                      page.art,
                                      fit: BoxFit.fill,
                                      isAntiAlias: true,
                                      filterQuality: FilterQuality.high,
                                    ),
                                  ),
                                  Positioned(
                                    left: u(72),
                                    top: u(1013),
                                    child: Text(
                                      page.headline,
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontWeight: FontWeight.w900,
                                        fontSize: u(138),
                                        height: 147 / 138,
                                        letterSpacing: u(-6),
                                        color: kInk,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: u(72),
                                    top: u(1515),
                                    child: Text(
                                      page.body,
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontWeight: FontWeight.w400,
                                        fontSize: u(46),
                                        height: 72 / 46,
                                        color: kMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),

                        // Header: brand mark + wordmark + Skip (above pager for hits).
                        Positioned(
                          left: u(50),
                          top: u(45),
                          width: u(96),
                          height: u(100),
                          child: Image.asset(
                            'assets/images/nearzoop_logo.png',
                            fit: BoxFit.fill,
                            isAntiAlias: true,
                            filterQuality: FilterQuality.high,
                          ),
                        ),
                        Positioned(
                          left: u(155),
                          top: u(54),
                          child: Text(
                            'NearZoop',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w900,
                              fontSize: u(55),
                              letterSpacing: u(-0.6),
                              color: kInk,
                            ),
                          ),
                        ),
                        Positioned(
                          right: u(71),
                          top: u(60),
                          child: TapFeedback.link(
                            onTap: _finish,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: u(6),
                                vertical: u(4),
                              ),
                              child: Text(
                                'Skip',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.w700,
                                  fontSize: u(44),
                                  color: kMuted,
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Page indicator dots.
                        Positioned(
                          left: u(73),
                          top: u(2276),
                          height: u(27),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List<Widget>.generate(_pages.length, (
                              int i,
                            ) {
                              final bool active = i == _index;
                              return Padding(
                                padding: EdgeInsets.only(right: u(21)),
                                child: TapFeedback.pill(
                                  onTap: () => _controller.animateToPage(
                                    i,
                                    duration: const Duration(milliseconds: 280),
                                    curve: Curves.easeOut,
                                  ),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOut,
                                    width: active ? u(81) : u(22),
                                    height: active ? u(24) : u(22),
                                    decoration: BoxDecoration(
                                      color: active ? kInk : kDot,
                                      borderRadius: BorderRadius.circular(
                                        active ? u(12) : u(11),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),

                        // Sticker CTA with hard ink offset border/shadow.
                        Positioned(
                          right: u(67),
                          top: u(2214),
                          child: TapFeedback.sticker(
                            onTap: _next,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOut,
                              width: _index == _pages.length - 1
                                  ? u(389)
                                  : u(329),
                              height: u(161),
                              decoration: BoxDecoration(
                                color: kInk,
                                borderRadius: BorderRadius.circular(u(45)),
                              ),
                              child: Padding(
                                padding: EdgeInsets.only(
                                  left: u(6),
                                  top: u(6),
                                  right: u(12),
                                  bottom: u(12),
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: kOrange,
                                    borderRadius: BorderRadius.circular(u(40)),
                                  ),
                                  alignment: Alignment.center,
                                  child: _index == _pages.length - 1
                                      ? Text(
                                          'Find offers',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontWeight: FontWeight.w700,
                                            fontSize: u(52),
                                            color: kWhite,
                                          ),
                                        )
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'Next',
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontWeight: FontWeight.w700,
                                                fontSize: u(52),
                                                color: kWhite,
                                              ),
                                            ),
                                            SizedBox(width: u(10)),
                                            CustomPaint(
                                              size: Size(u(42), u(42)),
                                              painter: _ChevronPainter(),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ),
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

class _ChevronPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.16
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Path path = Path()
      ..moveTo(size.width * 0.34, size.height * 0.22)
      ..lineTo(size.width * 0.66, size.height * 0.5)
      ..lineTo(size.width * 0.34, size.height * 0.78);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
