import 'src/analytics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'coupon_pass_screen.dart';
import 'data_service.dart';
import 'home_screen.dart';
import 'phone_auth_service.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kTagBeige = Color(0xFFFFEFD2);

/// My coupons (design): claimed coupons from the server
/// (`coupons` where customerUid == me), tabbed Active / Used /
/// Expired with live counts. Tapping opens the coupon pass.
/// Revoked coupons sit under Expired (their pass shows REVOKED).
class MyCouponsScreen extends StatefulWidget {
  const MyCouponsScreen({
    super.key,
    this.offers = const <HomeOffer>[],
    this.initialCoupons,
    this.dataService,
    this.phoneAuthService,
    this.signedInPhone,
    this.sessionExpired = false,
  });

  /// Catalogue to resolve tile artwork for a coupon's offer.
  final List<HomeOffer> offers;

  /// Pre-loaded coupons (tests). Null streams from [dataService].
  final List<CouponRecord>? initialCoupons;

  final NearZoopDataService? dataService;
  final PhoneAuthService? phoneAuthService;
  final String? signedInPhone;

  /// Shows the session-expired dialog immediately (tests / a
  /// permission-denied stream surfaces the same dialog live).
  final bool sessionExpired;

  @override
  State<MyCouponsScreen> createState() => _MyCouponsScreenState();
}

class _MyCouponsScreenState extends State<MyCouponsScreen> {
  List<CouponRecord> _coupons = <CouponRecord>[];
  StreamSubscription<List<CouponRecord>>? _sub;
  int _tab = 0; // 0 active, 1 used, 2 expired(+revoked)
  bool _loaded = false;
  bool _sessionExpiredShown = false;

  bool get _signedIn =>
      (widget.signedInPhone ?? '').isNotEmpty || widget.initialCoupons != null;

  @override
  void initState() {
    super.initState();
    trackScreen('my_coupons');
    if (widget.initialCoupons != null) {
      _coupons = List<CouponRecord>.from(widget.initialCoupons!);
      _loaded = true;
    } else if (_signedIn) {
      NearZoopDataService? service = widget.dataService;
      if (service == null) {
        try {
          service = NearZoopDataService();
        } catch (_) {
          service = null;
        }
      }
      if (service != null) {
        _sub = service.watchMyCoupons().listen(
          (List<CouponRecord> list) {
            if (!mounted) return;
            setState(() {
              _coupons = list;
              _loaded = true;
            });
          },
          onError: (Object _) {
            if (!mounted) return;
            setState(() => _loaded = true);
            _showSessionExpired();
          },
        );
      } else {
        _loaded = true;
      }
    } else {
      _loaded = true;
    }
    if (widget.sessionExpired) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showSessionExpired(),
      );
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _showSessionExpired() async {
    if (_sessionExpiredShown || !mounted) return;
    _sessionExpiredShown = true;
    final double u = MediaQuery.sizeOf(context).width / 396;
    final String? choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: _kCream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24 * u),
          side: BorderSide(color: _kInk, width: 2 * u),
        ),
        title: Text(
          'Please sign in again',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 24 * u,
            color: _kInk,
          ),
        ),
        content: Text(
          'Your session expired for security. Your saved offers and '
          'claimed coupons are safe — sign in to see them.',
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
                  label: 'Sign in',
                  width: double.infinity,
                  height: 54 * u,
                  fontSize: 16 * u,
                  onTap: () => Navigator.of(dialogContext).pop('signin'),
                ),
                SizedBox(height: 10 * u),
                TapFeedback.sticker(
                  onTap: () => Navigator.of(dialogContext).pop('guest'),
                  child: Container(
                    height: 54 * u,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _kWhite,
                      borderRadius: BorderRadius.circular(16 * u),
                      border: Border.all(color: _kInk, width: 2 * u),
                    ),
                    child: Text(
                      'Keep browsing as guest',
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
    if (!mounted || choice == null) return;
    if (choice == 'signin') {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => SignInScreen(
            phoneAuthService: widget.phoneAuthService,
            title: 'Sign in to see your coupons',
            subtitle: 'Sign in to see coupons you’ve claimed.',
          ),
        ),
      );
      if (!mounted) return;
    }
    Navigator.of(context).pop();
  }

  List<CouponRecord> _forTab(int tab, DateTime now) {
    return _coupons.where((CouponRecord c) {
      final CouponState s = c.stateAt(now);
      return switch (tab) {
        0 => s == CouponState.valid,
        1 => s == CouponState.used,
        _ => s == CouponState.expired || s == CouponState.revoked,
      };
    }).toList();
  }

  HomeOffer? _offerFor(CouponRecord c) {
    for (final HomeOffer o in widget.offers) {
      if (o.id == c.offerId || o.id.endsWith('_${c.offerId}')) return o;
      if (o.shopUid == c.shopUid && o.title == c.offerTitle) return o;
    }
    return null;
  }

  Future<void> _openCoupon(CouponRecord c) async {
    final HomeOffer? offer = _offerFor(c);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CouponPassScreen(
          code: c.code,
          initialCoupon: c,
          headerColor: offer?.tileColor ?? const Color(0xFF7B5CFF),
          headerForeground: offer?.tileForeground ?? _kWhite,
          terms: offer?.description,
          dataService: widget.dataService,
        ),
      ),
    );
  }

  String _tileText(CouponRecord c, HomeOffer? offer) {
    final int? amount = parseRupeeAmount(c.discountLabel ?? offer?.tileLabel);
    if (amount != null) return '₹$amount';
    if (offer != null) return offer.tileLabel;
    return c.offerTitle.split(' ').first;
  }

  String _tileSub(CouponRecord c, HomeOffer? offer) {
    if (offer != null) return offer.tileSub;
    final int? amount = parseRupeeAmount(c.discountLabel);
    final String label = c.discountLabel ?? '';
    if (amount != null && label.toUpperCase().contains('OFF')) return 'OFF';
    return 'OFFER';
  }

  String _statusLine(CouponRecord c, DateTime now) {
    final CouponState s = c.stateAt(now);
    switch (s) {
      case CouponState.valid:
        final DateTime? until = c.validUntil;
        if (until == null) return 'Single use';
        final Duration r = until.difference(now);
        if (r < const Duration(hours: 48)) {
          return 'Use within ${r.inHours} h ${r.inMinutes % 60} m';
        }
        return 'Valid till ${until.day} ${_month(until.month)}';
      case CouponState.used:
        return 'Used ${c.usedAt?.substring(0, 10) ?? ''}';
      case CouponState.revoked:
        return 'Revoked by shop';
      case CouponState.expired:
        return 'Expired';
    }
  }

  String _month(int m) => const <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][m - 1];

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final DateTime now = DateTime.now();
    final List<List<CouponRecord>> byTab = <List<CouponRecord>>[
      _forTab(0, now),
      _forTab(1, now),
      _forTab(2, now),
    ];
    const List<String> labels = <String>['Active', 'Used', 'Expired'];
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
                'My coupons',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 26 * u,
                  letterSpacing: -0.5 * u,
                  color: _kInk,
                ),
              ),
            ],
          ),
          SizedBox(height: 8 * u),
          Text(
            'Coupons you’ve claimed. Codes appear only once the shop’s system confirms them.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              fontSize: 14.5 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 16 * u),
          Wrap(
            spacing: 10 * u,
            children: <Widget>[
              for (int i = 0; i < 3; i++)
                TapFeedback.sticker(
                  onTap: () => setState(() => _tab = i),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 16 * u,
                      vertical: 10 * u,
                    ),
                    decoration: BoxDecoration(
                      color: _tab == i ? _kInk : _kWhite,
                      borderRadius: BorderRadius.circular(999 * u),
                      border: Border.all(color: _kInk, width: 1.8 * u),
                    ),
                    child: Text(
                      '${labels[i]} · ${byTab[i].length}',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 15 * u,
                        color: _tab == i ? _kWhite : _kInk,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 18 * u),
          if (!_signedIn)
            _empty(
              u,
              'Sign in to see your coupons.',
              'Coupons you claim live behind your account.',
            )
          else if (!_loaded)
            const SizedBox.shrink()
          else if (byTab[_tab].isEmpty)
            _empty(
              u,
              switch (_tab) {
                0 => 'No active coupons.',
                1 => 'No redeemed coupons yet.',
                _ => 'Nothing expired.',
              },
              switch (_tab) {
                0 => 'Claim an offer and its coupon will wait here.',
                1 => 'Confirmed redemptions will appear here.',
                _ => 'Coupons past their window land here.',
              },
            )
          else
            for (int i = 0; i < byTab[_tab].length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: 12 * u),
              _couponCard(u, byTab[_tab][i], now),
            ],
        ],
      ),
    );
  }

  Widget _couponCard(double u, CouponRecord c, DateTime now) {
    final HomeOffer? offer = _offerFor(c);
    final Color tileBg = offer?.tileColor ?? const Color(0xFF7B5CFF);
    final Color tileFg = offer?.tileForeground ?? _kWhite;
    final bool dead = c.stateAt(now) != CouponState.valid;
    return TapFeedback.sticker(
      onTap: () => _openCoupon(c),
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(20 * u),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 104 * u,
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(vertical: 18 * u),
              decoration: BoxDecoration(
                color: dead ? const Color(0xFFDCDCD4) : tileBg,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(18 * u),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    _tileText(c, offer),
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w900,
                      fontSize: 24 * u,
                      color: dead ? _kMuted : tileFg,
                    ),
                  ),
                  SizedBox(height: 3 * u),
                  Text(
                    _tileSub(c, offer),
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontWeight: FontWeight.w500,
                      fontSize: 11 * u,
                      letterSpacing: 1.4 * u,
                      color: dead ? _kMuted : tileFg,
                    ),
                  ),
                ],
              ),
            ),
            Container(width: 2 * u, color: _kInk),
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(16 * u),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      c.offerTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 16.5 * u,
                        height: 1.25,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 3 * u),
                    Text(
                      c.shopName,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w500,
                        fontSize: 14 * u,
                        color: _kMuted,
                      ),
                    ),
                    SizedBox(height: 9 * u),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 11 * u,
                        vertical: 6 * u,
                      ),
                      decoration: BoxDecoration(
                        color: dead ? const Color(0xFFEDEDE6) : _kTagBeige,
                        borderRadius: BorderRadius.circular(999 * u),
                      ),
                      child: Text(
                        _statusLine(c, now),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                          fontSize: 13 * u,
                          color: dead ? _kMuted : const Color(0xFFDD6B00),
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
    );
  }

  Widget _empty(double u, String title, String body) {
    return Padding(
      padding: EdgeInsets.only(top: 48 * u),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.confirmation_number_outlined,
            size: 44 * u,
            color: _kMuted,
          ),
          SizedBox(height: 14 * u),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 20 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 8 * u),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w500,
              fontSize: 14.5 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
        ],
      ),
    );
  }
}
