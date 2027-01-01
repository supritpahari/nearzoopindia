import 'package:material_ui/material_ui.dart';

import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kYellow = Color(0xFFF5B921);
const Color _kOrange = Color(0xFFFF4B2B);

/// Back soon (design): full-screen maintenance state. Shown when
/// the app is deliberately unavailable; [onRetry] re-checks.
class BackSoonScreen extends StatelessWidget {
  const BackSoonScreen({
    super.key,
    this.message = 'NearZoop is getting a quick tune-up. We’ll be back by 2:00 AM tonight.',
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: _kYellow,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          24 * u,
          insets.top + 64 * u,
          24 * u,
          insets.bottom + 24 * u,
        ),
        children: <Widget>[
          Text(
            'Back\nsoon.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 92 * u,
              height: 1.02,
              letterSpacing: -3 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 26 * u),
          Text(
            message,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w500,
              fontSize: 17 * u,
              height: 1.45,
              color: _kInk.withValues(alpha: 0.82),
            ),
          ),
          SizedBox(height: 26 * u),
          Align(
            alignment: Alignment.centerLeft,
            child: TapFeedback.sticker(
              onTap: onRetry ?? () {},
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 22 * u,
                  vertical: 14 * u,
                ),
                decoration: BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.circular(16 * u),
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
                    Icon(Icons.refresh, size: 20 * u, color: _kInk),
                    SizedBox(width: 9 * u),
                    Text(
                      'Try again',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 16 * u,
                        color: _kInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Uh-oh (design): full-screen server-error state with a retry and
/// an error reference for support reports.
class AppErrorScreen extends StatelessWidget {
  const AppErrorScreen({
    super.key,
    required this.errorRef,
    this.message =
        'Something went wrong on our side. Your saved offers are safe.',
    this.onRetry,
  });

  final String errorRef;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: _kCream,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          24 * u,
          insets.top + 64 * u,
          24 * u,
          insets.bottom + 24 * u,
        ),
        children: <Widget>[
          Text(
            'Uh-oh.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 92 * u,
              height: 1.02,
              letterSpacing: -3 * u,
              color: _kOrange,
            ),
          ),
          SizedBox(height: 24 * u),
          Text(
            message,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w500,
              fontSize: 17 * u,
              height: 1.45,
              color: _kInk.withValues(alpha: 0.85),
            ),
          ),
          SizedBox(height: 26 * u),
          Align(
            alignment: Alignment.centerLeft,
            child: SignInCta(
              label: 'Try again',
              icon: Icons.refresh,
              width: 190 * u,
              height: 56 * u,
              fontSize: 17 * u,
              onTap: onRetry ?? () {},
            ),
          ),
          SizedBox(height: 24 * u),
          Text(
            'ERROR REF  ·  $errorRef',
            style: TextStyle(
              fontFamily: 'IBMPlexMono',
              fontWeight: FontWeight.w500,
              fontSize: 13 * u,
              letterSpacing: 1.4 * u,
              color: _kMuted,
            ),
          ),
        ],
      ),
    );
  }
}
