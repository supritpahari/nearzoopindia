import 'src/analytics.dart';

import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'data_service.dart';
import 'sign_in_screen.dart';
import 'src/coupon_cache_store.dart';

const Color _kBg = Color(0xFFFFEFC4);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFDD6B00);
const Color _kRed = Color(0xFFD92D20);
const Color _kPinkBg = Color(0xFFFFE1E1);
const Color _kMintBg = Color(0xFFDFF3E6);
const Color _kGreyHeader = Color(0xFFDCDCD4);
const Color _kGreyText = Color(0xFF6F6A5E);

/// Coupon pass — the customer's scannable coupon (designs: valid /
/// offline / revoked / used).
///
/// Same logic as the web's CouponPass: the QR encodes ONLY the coupon
/// code (`NZ-XXXX-XXX`, margin 1) and the server doc `coupons/{code}`
/// is the source of truth — the merchant's scan is a single get on
/// that doc, and this screen streams the same doc so used/revoked
/// states appear live. State precedence matches the web's
/// `couponState`: used > revoked > expired > valid. Offline, the
/// last server snapshot cached on-device is shown behind the
/// "staff will verify it when they scan" banner.
class CouponPassScreen extends StatefulWidget {
  const CouponPassScreen({
    super.key,
    required this.code,
    this.initialCoupon,
    this.headerColor = const Color(0xFF7B5CFF),
    this.headerForeground = _kWhite,
    this.terms,
    this.offline = false,
    this.lastCheckedAt,
    this.dataService,
  });

  /// Server coupon code — also the Firestore doc id.
  final String code;

  /// Already-fetched server record (just-claimed, or tests). When a
  /// [dataService] is present the live doc replaces it as snapshots
  /// arrive.
  final CouponRecord? initialCoupon;

  /// Offer tile colour for the card header (design purple).
  final Color headerColor;
  final Color headerForeground;

  /// Offer terms copied at claim time, when known. Falls back to the
  /// always-true system terms.
  final String? terms;

  /// Force the offline-from-cache presentation (tests / no service).
  final bool offline;
  final DateTime? lastCheckedAt;

  final NearZoopDataService? dataService;

  @override
  State<CouponPassScreen> createState() => _CouponPassScreenState();
}

class _CouponPassScreenState extends State<CouponPassScreen> {
  CouponRecord? _coupon;
  StreamSubscription<CouponRecord?>? _sub;
  Timer? _ticker;
  bool _offline = false;
  DateTime? _lastCheckedAt;

  @override
  void initState() {
    super.initState();
    trackScreen('coupon_pass');
    _coupon = widget.initialCoupon;
    _offline = widget.offline;
    _lastCheckedAt = widget.lastCheckedAt;
    if (_coupon != null) unawaited(cacheCouponRecord(_coupon!));
    final NearZoopDataService? service = widget.dataService;
    if (service != null) {
      _sub = service
          .watchCoupon(widget.code)
          .listen(
            (CouponRecord? record) {
              if (!mounted || record == null) return;
              setState(() {
                _coupon = record;
                _offline = false;
                _lastCheckedAt = DateTime.now();
              });
              unawaited(cacheCouponRecord(record));
            },
            onError: (Object _) {
              if (!mounted) return;
              setState(() => _offline = true);
            },
          );
    } else if (_coupon == null) {
      unawaited(_loadCache());
    }
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadCache() async {
    final CachedCoupon? cached = await loadCachedCoupon(widget.code);
    if (!mounted || cached == null) return;
    setState(() {
      _coupon = cached.record;
      _offline = true;
      _lastCheckedAt = cached.checkedAt;
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  String get _spacedCode => widget.code.replaceAll('-', ' - ');

  String _fmtStamp(String iso) {
    final DateTime? dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    const List<String> months = <String>[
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
    ];
    final int h24 = dt.hour;
    final int h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final String ampm = h24 >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[dt.month - 1]}, $h12:${dt.minute.toString().padLeft(2, '0')} $ampm';
  }

  String _fmtTime(DateTime dt) {
    final DateTime local = dt.toLocal();
    final int h24 = local.hour;
    final int h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final String ampm = h24 >= 12 ? 'PM' : 'AM';
    return '$h12:${local.minute.toString().padLeft(2, '0')} $ampm';
  }

  String? _validityLine(CouponRecord coupon, DateTime now) {
    // Window = 24 h from claim, capped at the offer's end.
    final DateTime? end = coupon.validUntil;
    if (end == null) return 'Single use';
    final Duration remaining = end.difference(now);
    if (remaining.isNegative) return null; // state handles expiry
    if (remaining < const Duration(hours: 48)) {
      final int h = remaining.inHours;
      final int m = remaining.inMinutes % 60;
      return 'Valid for $h h $m m · single use';
    }
    return 'Valid till ${_fmtStamp(end.toIso8601String())} · single use';
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    final CouponRecord? coupon = _coupon;
    final DateTime now = DateTime.now();
    final CouponState? state = coupon?.stateAt(now);
    final bool isValid = state == CouponState.valid;
    final bool dead = state != null && !isValid;

    return Scaffold(
      backgroundColor: _kBg,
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
                'Coupon',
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
          if (coupon == null)
            _notFound(u)
          else ...<Widget>[
            if (state == CouponState.used)
              _banner(
                u,
                bg: _kMintBg,
                icon: Icons.check,
                text:
                    'Redeemed on ${_fmtStamp(coupon.usedAt!)}. '
                    'Confirmed by ${coupon.shopName}.',
              )
            else if (state == CouponState.revoked)
              _banner(
                u,
                bg: _kPinkBg,
                icon: Icons.info_outline,
                text:
                    'The shop withdrew this offer. Your coupon can’t be used.',
              )
            else if (state == CouponState.expired)
              _banner(
                u,
                bg: _kPinkBg,
                icon: Icons.schedule,
                text: 'This coupon expired with the offer.',
              )
            else if (_offline)
              _banner(
                u,
                bg: _kPinkBg,
                icon: Icons.wifi_off,
                text:
                    'Offline. QR shown from last check'
                    '${_lastCheckedAt != null ? ' at ${_fmtTime(_lastCheckedAt!)}' : ''} '
                    '— staff will verify it when they scan.',
              ),
            if (state != CouponState.valid || _offline)
              SizedBox(height: 14 * u),
            _card(u, coupon, state: state!, dead: dead, now: now),
            SizedBox(height: 24 * u),
            _sectionLabel(u, 'HOW TO USE'),
            SizedBox(height: 12 * u),
            _howTo(u, coupon.shopName),
            SizedBox(height: 22 * u),
            _sectionLabel(u, 'TERMS'),
            SizedBox(height: 10 * u),
            Text(
              (widget.terms ?? '').isNotEmpty
                  ? widget.terms!
                  : 'One claim per person · Single use · '
                        'Opening this screen doesn’t redeem the coupon.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                fontSize: 15 * u,
                height: 1.45,
                color: _kMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _banner(
    double u, {
    required Color bg,
    required IconData icon,
    required String text,
  }) {
    return Container(
      padding: EdgeInsets.all(14 * u),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16 * u),
        border: Border.all(color: _kInk, width: 1.6 * u),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 20 * u, color: _kInk),
          SizedBox(width: 12 * u),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                fontSize: 15 * u,
                height: 1.35,
                color: _kInk,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(
    double u,
    CouponRecord coupon, {
    required CouponState state,
    required bool dead,
    required DateTime now,
  }) {
    final Color headerBg = dead ? _kGreyHeader : widget.headerColor;
    final Color headerFg = dead ? _kGreyText : widget.headerForeground;
    final String? validity = state == CouponState.valid
        ? _validityLine(coupon, now)
        : null;
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(26 * u),
        border: Border.all(color: _kInk, width: 2.4 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(4 * u, 4 * u), blurRadius: 0),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: EdgeInsets.fromLTRB(22 * u, 20 * u, 22 * u, 18 * u),
            decoration: BoxDecoration(
              color: headerBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(23 * u)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  coupon.shopName.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'IBMPlexMono',
                    fontWeight: FontWeight.w500,
                    fontSize: 12.5 * u,
                    letterSpacing: 1.8 * u,
                    color: headerFg,
                  ),
                ),
                SizedBox(height: 8 * u),
                Text(
                  coupon.offerTitle,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w900,
                    fontSize: 28 * u,
                    height: 1.12,
                    letterSpacing: -0.4 * u,
                    color: headerFg,
                  ),
                ),
              ],
            ),
          ),
          _DashedLine(u),
          Padding(
            padding: EdgeInsets.fromLTRB(22 * u, 20 * u, 22 * u, 22 * u),
            child: Column(
              children: <Widget>[
                _qrBox(u, dead: dead, state: state),
                SizedBox(height: 18 * u),
                Text(
                  _spacedCode,
                  style: TextStyle(
                    fontFamily: 'IBMPlexMono',
                    fontWeight: FontWeight.w600,
                    fontSize: 23 * u,
                    letterSpacing: 3 * u,
                    color: dead ? _kMuted : _kInk,
                    decoration: dead ? TextDecoration.lineThrough : null,
                    decorationColor: _kMuted,
                    decorationThickness: 2,
                  ),
                ),
                if (validity != null) ...<Widget>[
                  SizedBox(height: 10 * u),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.schedule, size: 19 * u, color: _kOrange),
                      SizedBox(width: 7 * u),
                      Text(
                        validity,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5 * u,
                          color: _kOrange,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _qrBox(double u, {required bool dead, required CouponState state}) {
    // The QR encodes only the server code — identical to the web
    // (`qr.toString(code, {margin: 1})`), so any scanner the merchant
    // uses reads the same payload. Validity is decided by the doc.
    final Widget qr = QrImageView(
      data: widget.code,
      version: QrVersions.auto,
      size: 228 * u,
      backgroundColor: _kWhite,
      padding: EdgeInsets.zero,
    );
    return Container(
      padding: EdgeInsets.all(14 * u),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(20 * u),
        border: Border.all(color: _kInk, width: 2 * u),
      ),
      child: dead
          ? Stack(
              alignment: Alignment.center,
              children: <Widget>[
                ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                  child: qr,
                ),
                Transform.rotate(
                  angle: -0.13,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 18 * u,
                      vertical: 7 * u,
                    ),
                    decoration: BoxDecoration(
                      color: _kWhite,
                      borderRadius: BorderRadius.circular(10 * u),
                      border: Border.all(color: _kRed, width: 3 * u),
                    ),
                    child: Text(
                      switch (state) {
                        CouponState.used => 'USED',
                        CouponState.revoked => 'REVOKED',
                        CouponState.expired => 'EXPIRED',
                        CouponState.valid => '',
                      },
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 27 * u,
                        letterSpacing: 1.5 * u,
                        color: _kRed,
                      ),
                    ),
                  ),
                ),
              ],
            )
          : qr,
    );
  }

  Widget _howTo(double u, String shopName) {
    final List<String> steps = <String>[
      'At billing, show this QR to staff at $shopName.',
      'Staff scan it in the NearZoop Business app.',
      'The coupon is marked used only after their scan succeeds.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (int i = 0; i < steps.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i < steps.length - 1 ? 10 * u : 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 26 * u,
                  child: Text(
                    '${i + 1}.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 16 * u,
                      height: 1.45,
                      color: _kInk,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    steps[i],
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w400,
                      fontSize: 16 * u,
                      height: 1.45,
                      color: _kInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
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

  Widget _notFound(double u) {
    return Padding(
      padding: EdgeInsets.only(top: 64 * u),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.confirmation_number_outlined,
            size: 44 * u,
            color: _kMuted,
          ),
          SizedBox(height: 14 * u),
          Text(
            'Coupon not found.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 22 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 8 * u),
          Text(
            'This code isn’t on the server. It may have been claimed on another device.',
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

/// Dashed perforation between the card header and the QR body.
class _DashedLine extends StatelessWidget {
  const _DashedLine(this.u);

  final double u;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 2.4 * u,
      child: CustomPaint(painter: _DashPainter()),
    );
  }
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = _kInk
      ..strokeWidth = size.height
      ..style = PaintingStyle.stroke;
    const double dash = 11;
    const double gap = 8;
    for (double x = 0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + dash, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
