import 'src/analytics.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'otp_screen.dart';
import 'account_setup_screen.dart';
import 'phone_auth_service.dart';
import 'src/new_account_store.dart';
import 'widgets/tap_feedback.dart';

const Color kSignInCream = Color(0xFFFFF4E0);
const Color kSignInInk = Color(0xFF1B1A17);
const Color kSignInMuted = Color(0xFF6A6152);
const Color kSignInOrange = Color(0xFFFF4B2B);
const Color kSignInWhite = Color(0xFFFFFFFF);
const Color kSignInError = Color(0xFFC62F1B);

/// Circular back button (white sticker) used by both sign-in screens.
/// [diameter] and [iconSize] are design-canvas pixels scaled by the caller.
class SignInBackButton extends StatelessWidget {
  const SignInBackButton({
    super.key,
    required this.onTap,
    this.diameter = 48,
    this.iconSize = 18,
  });
  final VoidCallback onTap;
  final double diameter;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return TapFeedback.sticker(
      onTap: onTap,
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          color: kSignInWhite,
          shape: BoxShape.circle,
          border: Border.all(color: kSignInInk, width: diameter * 0.055),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: kSignInInk,
              offset: Offset(diameter * 0.07, diameter * 0.07),
              blurRadius: 0,
            ),
          ],
        ),
        child: Icon(
          Icons.arrow_back_ios_new,
          size: iconSize,
          color: kSignInInk,
        ),
      ),
    );
  }
}

/// Top bar: back button left, \"Not now\" right (guest escape hatch).
/// [u] scales design-canvas pixels to logical pixels.
class SignInTopBar extends StatelessWidget {
  const SignInTopBar({
    super.key,
    required this.onBack,
    required this.onSkip,
    required this.u,
  });
  final VoidCallback onBack;
  final VoidCallback onSkip;
  final double Function(double) u;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SignInBackButton(onTap: onBack, diameter: u(119), iconSize: u(56)),
        const Spacer(),
        TapFeedback.link(
          onTap: onSkip,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: u(18), vertical: u(24)),
            child: Text(
              'Not now',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: u(45),
                color: kSignInMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Primary sticker CTA (orange, or white when [filled] is false) with a
/// busy state. Press feedback is a true sticker sink: the button slides
/// down-right into its hard ink shadow (shadow offset animates to zero)
/// instead of scaling, matching the design's sticker language.
/// [width]/[height]/[fontSize] are scaled logical pixels from the caller.
class SignInCta extends StatefulWidget {
  const SignInCta({
    super.key,
    required this.label,
    required this.onTap,
    required this.width,
    required this.height,
    required this.fontSize,
    this.busy = false,
    this.filled = true,
    this.icon,
  });
  final String label;
  final VoidCallback? onTap;
  final double width;
  final double height;
  final double fontSize;
  final bool busy;
  final bool filled;
  final IconData? icon;

  @override
  State<SignInCta> createState() => _SignInCtaState();
}

class _SignInCtaState extends State<SignInCta> {
  @override
  Widget build(BuildContext context) {
    final Color bg = widget.filled ? kSignInOrange : kSignInWhite;
    final Color fg = widget.filled ? kSignInWhite : kSignInInk;
    final double shadow = widget.height * 0.07;

    final BorderRadius radius = BorderRadius.circular(widget.height * 0.2);
    // Sticker construction: a hard ink shadow sits BEHIND the opaque
    // Material face (a shadow on the face itself would paint over it),
    // and the face carries the default Material ripple.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: kSignInInk,
            offset: Offset(shadow, shadow),
            blurRadius: 0,
          ),
        ],
      ),
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: kSignInInk, width: widget.height * 0.055),
        ),
        elevation: 0,
        child: InkWell(
          borderRadius: radius,
          splashColor: fg.withValues(alpha: 0.18),
          highlightColor: fg.withValues(alpha: 0.08),
          onTap: widget.busy ? null : widget.onTap,
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: Center(
              child: widget.busy
                  ? SizedBox(
                      width: widget.fontSize * 1.3,
                      height: widget.fontSize * 1.3,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: fg,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (widget.icon != null) ...<Widget>[
                          Icon(
                            widget.icon,
                            size: widget.fontSize * 1.15,
                            color: fg,
                          ),
                          SizedBox(width: widget.fontSize * 0.6),
                        ],
                        Flexible(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w800,
                              fontSize: widget.fontSize,
                              color: fg,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fine print shown under both sign-in screens.
class SignInFinePrint extends StatelessWidget {
  const SignInFinePrint({super.key, this.fontSize = 13.5});
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w400,
          fontSize: fontSize,
          height: 1.45,
          color: kSignInMuted,
        ),
        children: <TextSpan>[
          TextSpan(
            text: 'You can browse every offer without an account. By continuing you agree to our ',
          ),
          TextSpan(
            text: 'Terms',
            style: TextStyle(decoration: TextDecoration.underline),
          ),
          TextSpan(text: ' and '),
          TextSpan(
            text: 'Privacy Policy',
            style: TextStyle(decoration: TextDecoration.underline),
          ),
          TextSpan(text: '.'),
        ],
      ),
    );
  }
}

/// Fixed design frame shared by both sign-in screens: the 1236x2676 design
/// canvas is scaled uniformly (like splash / onboarding / location) so the
/// layout is identical on every device instead of reflowing like a webpage.
/// [builder] receives `u`, the design-pixel scaler.
class SignInFrame extends StatelessWidget {
  const SignInFrame({super.key, required this.builder});
  final Widget Function(double Function(double) u) builder;

  static const double designWidth = 1236;
  static const double designHeight = 2676;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: kSignInCream,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: kSignInWhite,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.dark,
        systemNavigationBarContrastEnforced: true,
      ),
      child: Scaffold(
        backgroundColor: kSignInCream,
        // Width-based scaling means the keyboard resizing the body no
        // longer changes the scale (the old height-contain formula
        // collapsed the whole screen while typing); the scroll view
        // below keeps every control reachable when the keyboard is up.
        resizeToAvoidBottomInset: true,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final EdgeInsets insets = MediaQuery.paddingOf(context);
            // Scale by WIDTH only — same rule as every other screen
            // (u = width / designWidthLogical). The old min(width,height)
            // contain fit shrank text and buttons on tall phones because
            // the 892dp design canvas is taller than the usable area.
            final double scale =
                (constraints.maxWidth - insets.horizontal) / (designWidth / 3);
            double u(double designPx) => designPx / 3 * scale;
            final double frameHeight = u(designHeight);
            // The design canvas carries ~35% empty cream below the
            // content, so at width scale the frame can be a little
            // taller than the viewport. Lock scrolling unless the
            // keyboard is up (then the form must stay reachable).
            final bool keyboardOpen =
                MediaQuery.viewInsetsOf(context).bottom > 0;
            return ColoredBox(
              color: kSignInCream,
              child: SingleChildScrollView(
                physics: keyboardOpen
                    ? const ClampingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  top: insets.top,
                  bottom: insets.bottom,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: u(designWidth),
                    height: frameHeight,
                    child: builder(u),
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

/// The Indian flag from the design, drawn with shapes (saffron / white /
/// green stripes + navy chakra) instead of the regional-indicator emoji,
/// which renders as the letters "I" and "N" on devices without an
/// colour-emoji font.
class SignInIndiaFlag extends StatelessWidget {
  const SignInIndiaFlag({super.key, required this.width, required this.height});
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height * 0.14),
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          children: <Widget>[
            const Expanded(
              child: SizedBox.expand(
                child: ColoredBox(color: Color(0xFFFF9933)),
              ),
            ),
            Expanded(
              child: SizedBox.expand(
                child: ColoredBox(
                  color: kSignInWhite,
                  child: Center(
                    child: Container(
                      width: height * 0.24,
                      height: height * 0.24,
                      decoration: const BoxDecoration(
                        color: Color(0xFF06038D),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Expanded(
              child: SizedBox.expand(
                child: ColoredBox(color: Color(0xFF138808)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void showSignInSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: kSignInInk,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

/// Sign-in screen — phone entry with the Google button held
/// for a later iteration.
///
/// The [title] and [subtitle] are caller-supplied prompt copy, so the
/// same screen can ask for sign-in in any context (claim a coupon,
/// save offers, follow a shop, …) without code changes. Defaults keep
/// the current coupon-claim wording.
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    this.phoneAuthService,
    this.onSignedIn,
    this.title = 'Sign in to NearZoop',
    this.subtitle =
        'Sign in to claim this coupon so the shop can verify it\u2019s yours.',
  });

  /// Injectable for widget tests; defaults to the Firebase implementation.
  final PhoneAuthService? phoneAuthService;

  /// Called with the signed-in phone number after OTP verification.
  final void Function(String phoneNumber)? onSignedIn;

  /// Headline prompt, e.g. 'Sign in to save this offer'.
  final String title;

  /// Supporting line under the title explaining why sign-in is needed.
  final String subtitle;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  @override
  void initState() {
    super.initState();
    trackScreen('sign_in');
  }

  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  bool _newAccountViaAuto = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _skip() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop(false);
  }

  /// After a successful sign-in, brand-new accounts go through the
  /// one-time 3-step setup wizard (name/email → photo → interests)
  /// before returning to the caller. Returning users skip it.
  Future<void> _finish(
    String phoneNumber,
    PhoneAuthService service, {
    bool? newAccount,
  }) async {
    final bool isNew = newAccount ?? service.lastSignInWasNewUser;
    widget.onSignedIn?.call(phoneNumber);
    if (!mounted) return;
    if (isNew && !(await hasSeenNewAccountSetup()) && mounted) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => AccountSetupScreen(phoneNumber: phoneNumber),
        ),
      );
    }
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  String get _digits => _controller.text.replaceAll(RegExp(r'[^0-9]'), '');

  /// Display grouping from the design: `98300 45621` (5 + 5).
  String _grouped(String digits) {
    if (digits.length <= 5) return digits;
    return '${digits.substring(0, 5)} ${digits.substring(5)}';
  }

  void _onChanged(String value) {
    final String digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    final String capped = digits.length > 10 ? digits.substring(0, 10) : digits;
    final String formatted = _grouped(capped);
    if (formatted != value) {
      _controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _sendOtp() async {
    final String digits = _digits;
    final String? validationError = validateIndianPhone(digits);
    if (validationError != null) {
      setState(() => _error = validationError);
      return;
    }
    final String phoneNumber = '+91$digits';
    setState(() {
      _busy = true;
      _error = null;
    });

    final PhoneAuthService service =
        widget.phoneAuthService ?? FirebasePhoneAuthService();
    try {
      await service.requestCode(
        phoneNumber: phoneNumber,
        onNewAccount: (String phone, String uid) {
          _newAccountViaAuto = true;
        },
        onCodeSent: (String verificationId, int? resendToken) async {
          if (!mounted) return;
          setState(() => _busy = false);
          final bool? ok = await Navigator.of(context).push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => OtpScreen(
                phoneNumber: phoneNumber,
                verificationId: verificationId,
                resendToken: resendToken,
                phoneAuthService: service,
              ),
            ),
          );
          if (!mounted) return;
          if (ok == true) {
            await _finish(
              phoneNumber,
              service,
              newAccount: _newAccountViaAuto || service.lastSignInWasNewUser,
            );
          }
        },
        onAutoSignedIn: (String signedInPhone) {
          if (!mounted) return;
          setState(() => _busy = false);
          unawaited(
            _finish(
              signedInPhone,
              service,
              newAccount: _newAccountViaAuto || service.lastSignInWasNewUser,
            ),
          );
        },
        onFailed: (PhoneAuthException e) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = e.message;
          });
        },
      );
    } on PhoneAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Couldn["]t send the code. Please try again.';
      });
    }
  }

  void _onGoogleTap() {
    // Google sign-in is intentionally held for a later iteration.
    showSignInSnack(context, 'Google sign-in is coming soon.');
  }

  @override
  Widget build(BuildContext context) {
    // Fixed design frame (1236x2676 canvas), measured from
    // "14 _ Sign in _ phone". Content below the (real) status bar.
    return SignInFrame(
      builder: (double Function(double) u) {
        return Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              left: u(66),
              top: u(180),
              width: u(1073),
              child: SignInTopBar(onBack: _skip, onSkip: _skip, u: u),
            ),
            Positioned(
              left: u(96),
              top: u(364),
              width: u(1043),
              child: Text(
                widget.title,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: u(108),
                  height: 1.05,
                  letterSpacing: -u(3),
                  color: kSignInInk,
                ),
              ),
            ),
            Positioned(
              left: u(96),
              top: u(529),
              width: u(1043),
              child: Text(
                widget.subtitle,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w400,
                  fontSize: u(48),
                  height: 1.4,
                  color: kSignInMuted,
                ),
              ),
            ),
            // Phone row: +91 chip (drawn flag, no emoji) + number field.
            // Chip keeps its design width; the input is Expanded so the
            // row always exactly fills the content width, any phone size.
            Positioned(
              left: u(96),
              top: u(732),
              width: u(1043),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: u(251),
                    height: u(156),
                    child: Container(
                      decoration: BoxDecoration(
                        color: kSignInWhite,
                        borderRadius: BorderRadius.circular(u(28)),
                        border: Border.all(color: kSignInInk, width: u(6)),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: kSignInInk,
                            offset: Offset(u(10), u(10)),
                            blurRadius: 0,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          SignInIndiaFlag(width: u(54), height: u(38)),
                          SizedBox(width: u(18)),
                          Text(
                            '+91',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w800,
                              fontSize: u(48),
                              color: kSignInInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: u(37)),
                  Expanded(
                    child: SizedBox(
                      height: u(156),
                      child: Container(
                        decoration: BoxDecoration(
                          color: kSignInWhite,
                          borderRadius: BorderRadius.circular(u(28)),
                          border: Border.all(
                            color: _error != null ? kSignInError : kSignInInk,
                            width: u(6),
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: kSignInInk,
                              offset: Offset(u(10), u(10)),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        padding: EdgeInsets.symmetric(horizontal: u(48)),
                        alignment: Alignment.center,
                        child: TextField(
                          controller: _controller,
                          onChanged: _onChanged,
                          keyboardType: TextInputType.phone,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9 ]'),
                            ),
                          ],
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w600,
                            fontSize: u(56),
                            letterSpacing: u(1.2),
                            color: kSignInInk,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: '98300 45621',
                            hintStyle: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w500,
                              fontSize: u(56),
                              color: const Color(0xFFB4A88F),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Positioned(
                left: u(96),
                top: u(902),
                width: u(1043),
                child: Text(
                  _error!,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w600,
                    fontSize: u(41),
                    color: kSignInError,
                  ),
                ),
              ),
            Positioned(
              left: u(96),
              top: u(956),
              child: SignInCta(
                label: 'Send OTP',
                onTap: _sendOtp,
                busy: _busy,
                width: u(1043),
                height: u(140),
                fontSize: u(52),
              ),
            ),
            Positioned(
              left: u(96),
              top: u(1175),
              width: u(1043),
              child: Row(
                children: <Widget>[
                  const Expanded(child: Divider(color: Color(0xFFD8CDB4))),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: u(42)),
                    child: Text(
                      'or',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w500,
                        fontSize: u(42),
                        color: kSignInMuted,
                      ),
                    ),
                  ),
                  const Expanded(child: Divider(color: Color(0xFFD8CDB4))),
                ],
              ),
            ),
            Positioned(
              left: u(96),
              top: u(1290),
              child: SignInCta(
                label: 'Continue with Google',
                onTap: _onGoogleTap,
                filled: false,
                icon: Icons.public,
                width: u(1043),
                height: u(150),
                fontSize: u(48),
              ),
            ),
            Positioned(
              left: u(96),
              top: u(1534),
              width: u(1031),
              child: SignInFinePrint(fontSize: u(41)),
            ),
          ],
        );
      },
    );
  }
}

/// Validates a 10-digit Indian mobile number; returns an error or null.
String? validateIndianPhone(String digits) {
  if (digits.isEmpty) return 'Enter your phone number.';
  if (digits.length != 10) return 'Enter a 10-digit phone number.';
  if (!RegExp(r'^[6-9]').hasMatch(digits)) {
    return 'Enter a valid Indian mobile number.';
  }
  return null;
}

/// Masks a digits-only national number: 98300 … 21.
String maskNationalNumber(String digits) {
  if (digits.length < 7) return digits;
  return '${digits.substring(0, 5)} \u2026 ${digits.substring(digits.length - 2)}';
}
