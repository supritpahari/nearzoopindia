
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'phone_auth_service.dart';
import 'sign_in_screen.dart';

/// OTP entry: six boxed digits, resend countdown, verify CTA.
class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.phoneNumber,
    required this.verificationId,
    this.resendToken,
    this.phoneAuthService,
  });

  /// E.164 number the code was sent to, e.g. +919830045621.
  final String phoneNumber;
  final String verificationId;
  final int? resendToken;
  final PhoneAuthService? phoneAuthService;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const int _codeLength = 6;
  static const int _resendSeconds = 30;

  final List<TextEditingController> _controllers =
      List<TextEditingController>.generate(
          _codeLength, (_) => TextEditingController());
  final List<FocusNode> _focusNodes =
      List<FocusNode>.generate(_codeLength, (_) => FocusNode());

  String _verificationId = '';
  int? _resendToken;
  int _secondsLeft = _resendSeconds;
  Timer? _timer;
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
    return '+91 ' + maskNationalNumber(national);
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
  }

  @override
  void dispose() {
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
          showSignInSnack(context, 'New code sent to ' + _masked + '.');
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

  Widget _box(int index) {
    final bool focused = _focusNodes[index].hasFocus;
    final bool hasError = _error != null;
    return SizedBox(
      width: 52,
      height: 62,
      child: Container(
        decoration: BoxDecoration(
          color: kSignInWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: hasError
                ? kSignInError
                : focused
                    ? kSignInOrange
                    : kSignInInk,
            width: focused && !hasError ? 2.2 : 1.8,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: kSignInInk, offset: Offset(2.5, 2.5), blurRadius: 0),
          ],
        ),
        alignment: Alignment.center,
        child: TextField(
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'[0-9]')),
          ],
          style: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w800,
            fontSize: 24,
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
    return Scaffold(
      backgroundColor: kSignInCream,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          children: <Widget>[
            SignInTopBar(onBack: _skip, onSkip: _skip),
            const SizedBox(height: 26),
            const Text(
              'Enter the 6-digit code',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w900,
                fontSize: 38,
                height: 1.08,
                letterSpacing: -1,
                color: kSignInInk,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Sent by SMS to ' + _masked + '.',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                fontSize: 16,
                color: kSignInMuted,
              ),
            ),
            const SizedBox(height: 28),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[for (int i = 0; i < _codeLength; i++) _box(i)],
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  color: kSignInError,
                ),
              )
            else if (_secondsLeft > 0)
              Text.rich(
                TextSpan(
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w400,
                    fontSize: 14,
                    color: kSignInMuted,
                  ),
                  children: <TextSpan>[
                    const TextSpan(text: 'Resend in '),
                    TextSpan(
                      text: '0:' +
                          _secondsLeft.toString().padLeft(2, '0'),
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        color: kSignInInk,
                      ),
                    ),
                  ],
                ),
              )
            else
              GestureDetector(
                onTap: _resend,
                child: const Text(
                  'Resend code',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    decoration: TextDecoration.underline,
                    color: kSignInInk,
                  ),
                ),
              ),
            const SizedBox(height: 22),
            SignInCta(label: 'Verify & continue', onTap: _verify, busy: _busy),
            const SizedBox(height: 24),
            const SignInFinePrint(),
          ],
        ),
      ),
    );
  }
}
