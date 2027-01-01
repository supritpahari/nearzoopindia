import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sms_autofill/sms_autofill.dart';

import 'phone_auth_service.dart';
import 'src/analytics.dart';
import 'sign_in_screen.dart';

/// OTP entry: six boxed digits, resend countdown, verify CTA.
class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.phoneNumber,
    required this.verificationId,
    this.resendToken,
    this.phoneAuthService,
    this.autofillStream,
  });

  /// E.164 number the code was sent to, e.g. +919830045621.
  final String phoneNumber;
  final String verificationId;
  final int? resendToken;
  final PhoneAuthService? phoneAuthService;

  /// SMS-autofill code stream override (tests). Null uses the
  /// Android SMS Retriever stream; iOS uses the field's
  /// one-time-code autofill hint instead (no stream).
  final Stream<String>? autofillStream;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const int _codeLength = 6;
  static const int _resendSeconds = 30;

  final List<TextEditingController> _controllers =
      List<TextEditingController>.generate(
        _codeLength,
        (_) => TextEditingController(),
      );
  final List<FocusNode> _focusNodes = List<FocusNode>.generate(
    _codeLength,
    (_) => FocusNode(),
  );

  String _verificationId = '';
  int? _resendToken;
  int _secondsLeft = _resendSeconds;
  Timer? _timer;
  StreamSubscription<String>? _autofillSub;
  bool _busy = false;
  bool _clearing = false;
  String? _error;

  String get _code =>
      _controllers.map((TextEditingController c) => c.text).join();

  String get _masked {
    final String digits = widget.phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final String national = digits.length > 10
        ? digits.substring(digits.length - 10)
        : digits;
    return '+91 ${maskNationalNumber(national)}';
  }

  @override
  void initState() {
    super.initState();
    _verificationId = widget.verificationId;
    _resendToken = widget.resendToken;
    for (int i = 0; i < _codeLength; i++) {
      _controllers[i].addListener(_onDigitChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNodes[0].requestFocus();
    });
    _startCountdown();
    _startAutofill();
  }

  /// Android SMS Retriever autofill: when the OTP SMS arrives, its
  /// code fills the boxes and verifies automatically. iOS needs no
  /// stream (the first box carries the one-time-code hint); other
  /// platforms are no-ops. Never throws into the UI.
  void _startAutofill() {
    final Stream<String>? injected = widget.autofillStream;
    if (injected != null) {
      _autofillSub?.cancel();
      _autofillSub = injected.listen(
        _applyAutofilledCode,
        onError: (Object _) {},
      );
      return;
    }
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      unawaited(SmsAutoFill().listenForCode(smsCodeRegexPattern: '\\d{6}'));
      _autofillSub?.cancel();
      _autofillSub = SmsAutoFill().code.listen(
        _applyAutofilledCode,
        onError: (Object _) {},
      );
    } catch (_) {}
  }

  void _stopAutofill() {
    _autofillSub?.cancel();
    _autofillSub = null;
    if (widget.autofillStream == null && !kIsWeb && Platform.isAndroid) {
      unawaited(SmsAutoFill().unregisterListener().catchError((Object _) {}));
    }
  }

  void _applyAutofilledCode(String raw) {
    final String digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != _codeLength || _busy || !mounted) return;
    if (_error != null) setState(() => _error = null);
    _clearing = true;
    for (int i = 0; i < _codeLength; i++) {
      _controllers[i].text = digits[i];
    }
    _clearing = false;
    _focusNodes[_codeLength - 1].unfocus();
    unawaited(_verify());
  }

  @override
  void dispose() {
    _stopAutofill();
    _timer?.cancel();
    for (final TextEditingController c in _controllers) {
      c.dispose();
    }
    for (final FocusNode f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _secondsLeft -= 1;
        if (_secondsLeft <= 0) t.cancel();
      });
    });
  }

  void _onDigitChanged() {
    if (_clearing) return;
    if (_error != null && !_busy) setState(() => _error = null);
    final String code = _code;
    // Advance to the next empty box once a digit lands; step back on delete.
    for (int i = 0; i < _codeLength; i++) {
      if (_controllers[i].text.isEmpty) {
        if (_focusNodes[i].hasFocus) return;
        // Only auto-advance forward.
        final int filled = code.length;
        if (i == filled && filled > 0 && filled < _codeLength) {
          _focusNodes[i].requestFocus();
        }
        return;
      }
    }
    if (code.length == _codeLength) {
      _focusNodes[_codeLength - 1].unfocus();
      _verify();
    }
  }

  void _onBoxChanged(int index, String value) {
    final String digit = value.replaceAll(RegExp(r'[^0-9]'), '');
    // Paste: distribute pasted digits across the boxes.
    if (digit.length > 1) {
      String remaining = digit;
      for (int i = index; i < _codeLength && remaining.isNotEmpty; i++) {
        _controllers[i].text = remaining.substring(0, 1);
        remaining = remaining.substring(1);
      }
      if (_code.length == _codeLength) _verify();
      return;
    }
    _controllers[index].text = digit;
  }

  Future<void> _verify() async {
    final String code = _code;
    if (code.length != _codeLength || _busy) return;
    final PhoneAuthService service =
        widget.phoneAuthService ?? FirebasePhoneAuthService();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await service.confirmCode(_verificationId, code);
      track('signin_succeeded');
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PhoneAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
      _clearing = true;
      for (final TextEditingController c in _controllers) {
        c.clear();
      }
      _clearing = false;
      _focusNodes[0].requestFocus();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not verify the code. Please try again.';
      });
    }
  }

  Future<void> _resend() async {
    if (_secondsLeft > 0 || _busy) return;
    final PhoneAuthService service =
        widget.phoneAuthService ?? FirebasePhoneAuthService();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await service.requestCode(
        phoneNumber: widget.phoneNumber,
        forceResendingToken: _resendToken,
        onCodeSent: (String verificationId, int? resendToken) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _verificationId = verificationId;
            _resendToken = resendToken;
          });
          _startCountdown();
          // Re-arm the SMS listener for the fresh code.
          _stopAutofill();
          _startAutofill();
          showSignInSnack(context, 'New code sent to $_masked.');
        },
        onAutoSignedIn: (String _) {
          if (!mounted) return;
          Navigator.of(context).pop(true);
        },
        onFailed: (PhoneAuthException e) {
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = e.message;
          });
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not resend the code. Please try again.';
      });
    }
  }

  void _skip() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop(false);
  }

  Widget _box(int index, double Function(double) u) {
    final bool focused = _focusNodes[index].hasFocus;
    final bool hasError = _error != null;
    // AspectRatio (144:180 from the design) so the box height follows its
    // width at any screen size — the row below is Expanded-based, so the
    // six boxes always fit on one line and can never wrap or overflow.
    return AspectRatio(
      aspectRatio: 144 / 180,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: kSignInWhite,
          borderRadius: BorderRadius.circular(u(36)),
          border: Border.all(
            color: hasError
                ? kSignInError
                : focused
                ? kSignInOrange
                : kSignInInk,
            width: focused && !hasError ? u(7) : u(5.5),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: kSignInInk,
              offset: Offset(u(8), u(8)),
              blurRadius: 0,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: TextField(
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          // iOS one-time-code suggestion above the keyboard lands
          // the full code in the first box; _onBoxChanged then
          // distributes it across the six boxes and verifies.
          autofillHints: index == 0
              ? const <String>[AutofillHints.oneTimeCode]
              : null,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          // No blinking caret — the active box is shown by its border
          // turning orange (see the border logic above).
          showCursor: false,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'[0-9]')),
          ],
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w800,
            fontSize: u(84),
            color: kSignInInk,
          ),
          decoration: const InputDecoration(
            border: InputBorder.none,
            counterText: '',
            contentPadding: EdgeInsets.zero,
          ),
          onChanged: (String v) => _onBoxChanged(index, v),
          onTap: () => setState(() {}),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Fixed design frame (1236x2676 canvas), measured from
    // "14 _ Sign in _ OTP".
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
              top: u(400),
              width: u(1043),
              child: Text(
                'Enter the 6-\ndigit code',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: u(100),
                  height: 1.05,
                  letterSpacing: -u(2.5),
                  color: kSignInInk,
                ),
              ),
            ),
            Positioned(
              left: u(96),
              top: u(652),
              width: u(1043),
              child: Text(
                'Sent by SMS to $_masked.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w400,
                  fontSize: u(48),
                  color: kSignInMuted,
                ),
              ),
            ),
            Positioned(
              left: u(96),
              top: u(786),
              width: u(1043),
              child: Row(
                children: <Widget>[
                  for (int i = 0; i < _codeLength; i++) ...<Widget>[
                    if (i > 0) SizedBox(width: u(36)),
                    // Expanded: each box takes an equal share of the
                    // designed row width — always one row, any phone width.
                    Expanded(child: _box(i, u)),
                  ],
                ],
              ),
            ),
            Positioned(
              left: u(96),
              top: u(980),
              width: u(1043),
              child: _error != null
                  ? Text(
                      _error!,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w600,
                        fontSize: u(41),
                        color: kSignInError,
                      ),
                    )
                  : _secondsLeft > 0
                  ? Text.rich(
                      TextSpan(
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w400,
                          fontSize: u(42),
                          color: kSignInMuted,
                        ),
                        children: <TextSpan>[
                          const TextSpan(text: 'Resend in '),
                          TextSpan(
                            text:
                                '0:${_secondsLeft.toString().padLeft(2, '0')}',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w800,
                              color: kSignInInk,
                            ),
                          ),
                        ],
                      ),
                    )
                  : GestureDetector(
                      onTap: _resend,
                      child: Text(
                        'Resend code',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: u(42),
                          decoration: TextDecoration.underline,
                          color: kSignInInk,
                        ),
                      ),
                    ),
            ),
            Positioned(
              left: u(96),
              top: u(1137),
              child: SignInCta(
                label: 'Verify & continue',
                onTap: _verify,
                busy: _busy,
                width: u(1043),
                height: u(143),
                fontSize: u(52),
              ),
            ),
            Positioned(
              left: u(96),
              top: u(1378),
              width: u(1031),
              child: SignInFinePrint(fontSize: u(41)),
            ),
          ],
        );
      },
    );
  }
}
