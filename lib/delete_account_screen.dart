import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data_service.dart';
import 'src/analytics.dart';
import 'otp_screen.dart';
import 'phone_auth_service.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kRed = Color(0xFFD92D20);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kTagBeige = Color(0xFFFFEFD2);

/// Delete account (designs: consequences → OTP confirm dialog →
/// deletion requested). Confirming sends an OTP to the signed-in
/// number; on verification the deletion request is stamped on the
/// profile server-side and the user is signed out to guest mode.
/// The irreversible purge runs server-side within 30 days.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({
    super.key,
    required this.phoneNumber,
    this.phoneAuthService,
    this.dataService,
    this.onDeleted,
  });

  /// Signed-in phone (E.164 or formatted) — OTP goes here.
  final String phoneNumber;
  final PhoneAuthService? phoneAuthService;
  final NearZoopDataService? dataService;

  /// Called after the request is stamped (Home resets to guest).
  final VoidCallback? onDeleted;

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    trackScreen('delete_account');
  }

  String get _masked {
    final String digits = widget.phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 7) {
      final String tail = digits.substring(digits.length - 2);
      final String head = digits.substring(0, digits.length - 7);
      return '+$head ••• $tail';
    }
    return widget.phoneNumber;
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  Future<void> _confirmDialog() async {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: _kCream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24 * u),
          side: BorderSide(color: _kInk, width: 2 * u),
        ),
        title: Text(
          'Delete for good?',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 24 * u,
            color: _kInk,
          ),
        ),
        content: Text(
          'We’ll send an OTP to $_masked to confirm it’s you. '
          'This can’t be undone after 30 days.',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w400,
            fontSize: 15 * u,
            height: 1.4,
            color: _kMuted,
          ),
        ),
        actionsPadding: EdgeInsets.fromLTRB(18 * u, 0, 18 * u, 18 * u),
        actions: <Widget>[
          SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SignInCta(
                  label: 'Send OTP & delete',
                  width: double.infinity,
                  height: 54 * u,
                  fontSize: 16 * u,
                  busy: _busy,
                  onTap: _busy
                      ? null
                      : () => Navigator.of(dialogContext).pop(true),
                ),
                SizedBox(height: 10 * u),
                TapFeedback.sticker(
                  onTap: () => Navigator.of(dialogContext).pop(false),
                  child: Container(
                    height: 54 * u,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _kWhite,
                      borderRadius: BorderRadius.circular(16 * u),
                      border: Border.all(color: _kInk, width: 2 * u),
                    ),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 16 * u,
                        color: _kInk,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    await _sendOtpAndDelete();
  }

  Future<void> _sendOtpAndDelete() async {
    PhoneAuthService? auth = widget.phoneAuthService;
    if (auth == null) {
      try {
        auth = FirebasePhoneAuthService();
      } catch (_) {
        _snack('OTP isn’t available right now.');
        return;
      }
    }
    setState(() => _busy = true);
    // requestCode is callback-based; bridge code-sent into a future.
    final Completer<String?> verification = Completer<String?>();
    try {
      await auth.requestCode(
        phoneNumber: widget.phoneNumber.startsWith('+')
            ? widget.phoneNumber
            : '+91${widget.phoneNumber.replaceAll(RegExp(r'[^0-9]'), '')}',
        onCodeSent: (String verificationId, int? _) {
          if (!verification.isCompleted) verification.complete(verificationId);
        },
        onAutoSignedIn: (_) {
          if (!verification.isCompleted) verification.complete('auto');
        },
        onFailed: (PhoneAuthException e) {
          if (!verification.isCompleted) verification.complete(null);
          if (mounted) _snack(e.message);
        },
      );
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      _snack('Couldn’t send the OTP. Try again.');
      return;
    }
    final String? verificationId = await verification.future;
    if (!mounted) return;
    setState(() => _busy = false);
    if (verificationId == null) return;
    bool verified = verificationId == 'auto';
    if (!verified) {
      final bool? ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => OtpScreen(
            phoneNumber: widget.phoneNumber,
            verificationId: verificationId,
            phoneAuthService: auth,
          ),
        ),
      );
      verified = ok == true;
    }
    if (!mounted || !verified) return;
    await _stampDeletion();
  }

  Future<void> _stampDeletion() async {
    setState(() => _busy = true);
    try {
      NearZoopDataService service = widget.dataService ?? NearZoopDataService();
      track('delete_account_requested');
      final String ref = await service.requestAccountDeletion();
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onDeleted?.call();
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(
          builder: (_) => DeletionRequestedScreen(ref: ref),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Couldn’t request deletion. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: _kCream,
      body: Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                18 * u,
                insets.top + 12 * u,
                18 * u,
                20 * u,
              ),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    SignInBackButton(
                      onTap: () => Navigator.of(context).pop(),
                      diameter: 48 * u,
                      iconSize: 18 * u,
                    ),
                    SizedBox(width: 14 * u),
                    Text(
                      'Delete account',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 24 * u,
                        letterSpacing: -0.5 * u,
                        color: _kInk,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 24 * u),
                Text(
                  'We’re sorry\nto see you go.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 34 * u,
                    height: 1.12,
                    letterSpacing: -0.6 * u,
                    color: _kInk,
                  ),
                ),
                SizedBox(height: 26 * u),
                _sectionLabel(u, 'WILL BE DELETED'),
                SizedBox(height: 12 * u),
                _trashRow(u, 'Your name and mobile number'),
                _trashRow(u, 'Saved offers and followed shops'),
                _trashRow(u, 'Notification preferences'),
                _trashRow(u, 'Unused coupons (they’ll stop working)'),
                SizedBox(height: 22 * u),
                _sectionLabel(u, 'KEPT WHERE THE LAW REQUIRES'),
                SizedBox(height: 12 * u),
                _lockRow(
                  u,
                  'Records of verified redemptions (shop accounting), up to 8 years, anonymised',
                ),
                _lockRow(u, 'Reports you submitted, without your identity'),
                SizedBox(height: 18 * u),
                Container(
                  padding: EdgeInsets.all(16 * u),
                  decoration: BoxDecoration(
                    color: _kTagBeige,
                    borderRadius: BorderRadius.circular(16 * u),
                    border: Border.all(color: _kInk, width: 1.8 * u),
                  ),
                  child: Text(
                    'You can still browse NearZoop as a guest afterwards. '
                    'Deletion completes within 30 days.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 15 * u,
                      height: 1.4,
                      color: _kInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _kInk, width: 1.6)),
            ),
            padding: EdgeInsets.fromLTRB(
              18 * u,
              14 * u,
              18 * u,
              insets.bottom + 12 * u,
            ),
            child: Column(
              children: <Widget>[
                TapFeedback.sticker(
                  onTap: _busy ? null : _confirmDialog,
                  child: Container(
                    height: 58 * u,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _kRed,
                      borderRadius: BorderRadius.circular(18 * u),
                      border: Border.all(color: _kInk, width: 2.2 * u),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: _kInk,
                          offset: Offset(3 * u, 3 * u),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.delete_outline,
                          size: 21 * u,
                          color: _kWhite,
                        ),
                        SizedBox(width: 9 * u),
                        Text(
                          _busy ? 'Working…' : 'Delete my account',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w900,
                            fontSize: 17 * u,
                            color: _kWhite,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 6 * u),
                TapFeedback.link(
                  animate: false,
                  onTap: _busy ? null : () => Navigator.of(context).pop(),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 10 * u),
                    child: Text(
                      'Keep my account',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5 * u,
                        color: _kInk,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(double u, String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'IBMPlexMono',
        fontWeight: FontWeight.w500,
        fontSize: 12 * u,
        letterSpacing: 1.6 * u,
        color: _kMuted,
      ),
    );
  }

  Widget _trashRow(double u, String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12 * u),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.delete_outline, size: 20 * u, color: _kRed),
          SizedBox(width: 12 * u),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                fontSize: 15.5 * u,
                height: 1.35,
                color: _kInk,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lockRow(double u, String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12 * u),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.lock_outline, size: 20 * u, color: _kMuted),
          SizedBox(width: 12 * u),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                fontSize: 15.5 * u,
                height: 1.35,
                color: _kMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Deletion requested (design): account deactivated, guest continue.
class DeletionRequestedScreen extends StatelessWidget {
  const DeletionRequestedScreen({
    super.key,
    required this.ref,
    this.onContinue,
  });

  final String ref;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: _kCream,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          18 * u,
          insets.top + 48 * u,
          18 * u,
          24 * u,
        ),
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.rotate(
              angle: -0.055,
              child: Container(
                width: 112 * u,
                height: 112 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _kOrange,
                  borderRadius: BorderRadius.circular(26 * u),
                  border: Border.all(color: _kInk, width: 2.2 * u),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: _kInk,
                      offset: Offset(3 * u, 3 * u),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Icon(Icons.check, size: 52 * u, color: _kWhite),
              ),
            ),
          ),
          SizedBox(height: 26 * u),
          Text(
            'Deletion requested.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 32 * u,
              letterSpacing: -0.6 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 12 * u),
          Text(
            'Your account is now deactivated. Everything listed will be '
            'permanently deleted within 30 days. Sign in again before '
            'then to cancel.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              fontSize: 16 * u,
              height: 1.45,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 18 * u),
          Text(
            'REQUEST  ·  $ref  ·  STATUS: PROCESSING',
            style: TextStyle(
              fontFamily: 'IBMPlexMono',
              fontWeight: FontWeight.w500,
              fontSize: 13 * u,
              letterSpacing: 1.2 * u,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 22 * u),
          SignInCta(
            label: 'Continue as guest',
            width: double.infinity,
            height: 56 * u,
            fontSize: 17 * u,
            onTap: onContinue ?? () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
