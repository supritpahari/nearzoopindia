import 'package:material_ui/material_ui.dart';

import 'src/analytics.dart';

import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kGreen = Color(0xFF1E9E5A);

/// Privacy & terms (design): tabbed legal pages. Privacy copy is
/// the design's; both pages describe only what the app actually
/// does (measured from the current implementation).
class PrivacyTermsScreen extends StatefulWidget {
  const PrivacyTermsScreen({super.key, this.initialTab = 0});

  /// 0 = Privacy policy, 1 = Terms of service.
  final int initialTab;

  @override
  State<PrivacyTermsScreen> createState() => _PrivacyTermsScreenState();
}

class _PrivacyTermsScreenState extends State<PrivacyTermsScreen> {
  late int _tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    trackScreen('privacy_terms');
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: _kCream,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          18 * u,
          insets.top + 12 * u,
          18 * u,
          insets.bottom + 28 * u,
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
                'Privacy & terms',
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
          SizedBox(height: 18 * u),
          Row(
            children: <Widget>[
              _tabPill(u, 0, 'Privacy policy'),
              SizedBox(width: 10 * u),
              _tabPill(u, 1, 'Terms of service'),
            ],
          ),
          SizedBox(height: 16 * u),
          Text(
            'LAST UPDATED 1 OCT 2026',
            style: TextStyle(
              fontFamily: 'IBMPlexMono',
              fontWeight: FontWeight.w500,
              fontSize: 12 * u,
              letterSpacing: 1.6 * u,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 14 * u),
          if (_tab == 0) _privacy(u) else _terms(u),
        ],
      ),
    );
  }

  Widget _tabPill(double u, int tab, String label) {
    final bool selected = _tab == tab;
    return TapFeedback.sticker(
      onTap: () => setState(() => _tab = tab),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 18 * u, vertical: 11 * u),
        decoration: BoxDecoration(
          color: selected ? _kInk : _kWhite,
          borderRadius: BorderRadius.circular(999 * u),
          border: Border.all(color: _kInk, width: 1.8 * u),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w800,
            fontSize: 15 * u,
            color: selected ? _kWhite : _kInk,
          ),
        ),
      ),
    );
  }

  Widget _section(double u, String title, String body) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 22 * u,
            letterSpacing: -0.3 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 8 * u),
        Text(
          body,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w400,
            fontSize: 15 * u,
            height: 1.5,
            color: _kMuted,
          ),
        ),
      ],
    );
  }

  Widget _privacy(double u) {
    const List<String> shortVersion = <String>[
      'Location only while the app is open — never in background.',
      'You can deny location and choose an area by hand.',
      'We don’t sell your data.',
      'Delete your account any time from Settings.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: EdgeInsets.all(18 * u),
          decoration: BoxDecoration(
            color: _kTagBeige,
            borderRadius: BorderRadius.circular(20 * u),
            border: Border.all(color: _kInk, width: 2 * u),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'The short version',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 19 * u,
                  color: _kInk,
                ),
              ),
              SizedBox(height: 12 * u),
              for (final String line in shortVersion) ...<Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(Icons.check, size: 19 * u, color: _kGreen),
                    SizedBox(width: 10 * u),
                    Expanded(
                      child: Text(
                        line,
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
                SizedBox(height: 9 * u),
              ],
            ],
          ),
        ),
        SizedBox(height: 24 * u),
        _section(
          u,
          'Location',
          'We use your device’s location only to find offers near you, '
              'and only when you allow it. If you decline, choosing a '
              'locality gives you the same experience minus exact distances.',
        ),
        SizedBox(height: 22 * u),
        _section(
          u,
          'What we collect',
          'Your mobile number (if you sign in), saved offers, claimed '
              'coupons, and reports you submit. Basic usage data helps us '
              'see which offers are useful.',
        ),
        SizedBox(height: 22 * u),
        _section(
          u,
          'Sharing & retention',
          'Shops see anonymous counts (views, saves). When you claim '
              'a coupon, the shop sees the coupon code — not your phone '
              'number.',
        ),
        SizedBox(height: 22 * u),
        _section(
          u,
          'Your choices',
          'You can turn off notification categories any time in '
              'Settings, clear saved offers from the Saved tab, and '
              'delete your account from Settings. Deletion completes '
              'within 30 days; verified redemption records are kept '
              'anonymised where the law requires.',
        ),
      ],
    );
  }

  Widget _terms(double u) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _section(
          u,
          'Using NearZoop',
          'NearZoop shows offers published by independent local shops. '
              'Offers, prices and terms can change or end at any time — '
              'the shop’s word at the counter is final.',
        ),
        SizedBox(height: 22 * u),
        _section(
          u,
          'Offers & coupons',
          'One claim per person per offer. A claimed coupon is '
              'single-use, is marked used only when shop staff scan it, '
              'and must be used within 24 hours of claiming or before '
              'the offer ends, whichever is sooner. Claiming a coupon is '
              'not a purchase.',
        ),
        SizedBox(height: 22 * u),
        _section(
          u,
          'Reports',
          'You can report offers that look wrong, expired or '
              'misleading. Reports are reviewed by people; misuse of '
              'reporting can limit your account.',
        ),
        SizedBox(height: 22 * u),
        _section(
          u,
          'Accounts',
          'Keep your phone number secure — sign-in codes are sent to '
              'it. You can delete your account any time from Settings; '
              'deletion completes within 30 days and can’t be undone '
              'after that.',
        ),
        SizedBox(height: 22 * u),
        _section(
          u,
          'Liability',
          'We work to keep listings accurate, but shops set their own '
              'offers. NearZoop isn’t responsible for a shop’s pricing, '
              'quality or refusal to honour an offer — tell us via '
              'Report a problem and we’ll review it.',
        ),
      ],
    );
  }
}
