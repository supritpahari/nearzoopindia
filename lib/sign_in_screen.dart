
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'otp_screen.dart';
import 'phone_auth_service.dart';
import 'widgets/tap_feedback.dart';

const Color kSignInCream = Color(0xFFFFF4E0);
const Color kSignInInk = Color(0xFF1B1A17);
const Color kSignInMuted = Color(0xFF6A6152);
const Color kSignInOrange = Color(0xFFFF4B2B);
const Color kSignInWhite = Color(0xFFFFFFFF);
const Color kSignInError = Color(0xFFC62F1B);

/// Circular back button (white sticker) used by both sign-in screens.
class SignInBackButton extends StatelessWidget {
  const SignInBackButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TapFeedback.sticker(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: kSignInWhite,
          shape: BoxShape.circle,
          border: Border.all(color: kSignInInk, width: 1.8),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: kSignInInk, offset: Offset(2.5, 2.5), blurRadius: 0),
          ],
        ),
        child: const Icon(Icons.arrow_back_ios_new, size: 18, color: kSignInInk),
      ),
    );
  }
}

/// Top bar: back button left, \"Not now\" right (guest escape hatch).
class SignInTopBar extends StatelessWidget {
  const SignInTopBar({super.key, required this.onBack, required this.onSkip});
  final VoidCallback onBack;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SignInBackButton(onTap: onBack),
        const Spacer(),
        TapFeedback.link(
          onTap: onSkip,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text(
              'Not now',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: kSignInMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Primary orange sticker CTA with a busy state.
class SignInCta extends StatelessWidget {
  const SignInCta({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return TapFeedback.sticker(
      onTap: busy ? null : onTap,
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          color: kSignInOrange,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kSignInInk, width: 2),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: kSignInInk, offset: Offset(3, 3), blurRadius: 0),
          ],
        ),
        alignment: Alignment.center,
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: kSignInWhite,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: kSignInWhite,
                ),
              ),
      ),
    );
  }
}

/// Fine print shown under both sign-in screens.
class SignInFinePrint extends StatelessWidget {
  const SignInFinePrint({super.key});

  @override
  Widget build(BuildContext context) {
    return const Text.rich(
      TextSpan(
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w400,
          fontSize: 13.5,
          height: 1.45,
          color: kSignInMuted,
        ),
        children: <TextSpan>[
          TextSpan(
            text:
                'You can browse every offer without an account. By continuing you agree to our ',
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
class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    this.phoneAuthService,
    this.onSignedIn,
    this.subtitle =
        'Sign in to claim this coupon so the shop can verify it\u2019s yours.',
  });

  /// Injectable for widget tests; defaults to the Firebase implementation.
  final PhoneAuthService? phoneAuthService;

  /// Called with the signed-in phone number after OTP verification.
  final void Function(String phoneNumber)? onSignedIn;

  final String subtitle;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}


class _SignInScreenState extends State<SignInScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _skip() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop(false);
  }

  void _finish(String phoneNumber) {
    widget.onSignedIn?.call(phoneNumber);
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
    final String capped =
        digits.length > 10 ? digits.substring(0, 10) : digits;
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
          if (ok == true) _finish(phoneNumber);
        },
        onAutoSignedIn: (String signedInPhone) {
          if (!mounted) return;
          setState(() => _busy = false);
          _finish(signedInPhone);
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
    return Scaffold(
      backgroundColor: kSignInCream,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          children: <Widget>[
            SignInTopBar(onBack: _skip, onSkip: _skip),
            const SizedBox(height: 26),
            const Text(
              'Sign in to NearZoop',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w900,
                fontSize: 38,
                height: 1.05,
                letterSpacing: -1,
                color: kSignInInk,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.subtitle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                fontSize: 16,
                height: 1.45,
                color: kSignInMuted,
              ),
            ),
            const SizedBox(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: kSignInWhite,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kSignInInk, width: 2),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                          color: kSignInInk,
                          offset: Offset(3, 3),
                          blurRadius: 0),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    '\u{1F1EE} \u{1F1F3}  +91',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      color: kSignInInk,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 58,
                    decoration: BoxDecoration(
                      color: kSignInWhite,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _error != null ? kSignInError : kSignInInk,
                        width: 2,
                      ),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                            color: kSignInInk,
                            offset: Offset(3, 3),
                            blurRadius: 0),
                      ],
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _controller,
                      onChanged: _onChanged,
                      keyboardType: TextInputType.phone,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(
                            RegExp(r'[0-9 ]')),
                      ],
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        letterSpacing: 0.4,
                        color: kSignInInk,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: '98300 45621',
                        hintStyle: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w500,
                          fontSize: 18,
                          color: Color(0xFFB4A88F),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  color: kSignInError,
                ),
              ),
            ],
            const SizedBox(height: 18),
            SignInCta(label: 'Send OTP', onTap: _sendOtp, busy: _busy),
            const SizedBox(height: 26),
            Row(
              children: <Widget>[
                const Expanded(child: Divider(color: Color(0xFFD8CDB4))),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    'or',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                      color: kSignInMuted,
                    ),
                  ),
                ),
                const Expanded(child: Divider(color: Color(0xFFD8CDB4))),
              ],
            ),
            const SizedBox(height: 22),
            TapFeedback.sticker(
              onTap: _onGoogleTap,
              child: Container(
                height: 58,
                decoration: BoxDecoration(
                  color: kSignInWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kSignInInk, width: 2),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                        color: kSignInInk,
                        offset: Offset(3, 3),
                        blurRadius: 0),
                  ],
                ),
                alignment: Alignment.center,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.public, size: 20, color: kSignInInk),
                    SizedBox(width: 10),
                    Text(
                      'Continue with Google',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: kSignInInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const SignInFinePrint(),
          ],
        ),
      ),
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
