import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data_service.dart';
import 'home_screen.dart';
import 'phone_auth_service.dart';
import 'sign_in_screen.dart';
import 'widgets/tap_feedback.dart';

const Color _kCream = Color(0xFFFFF4E0);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1B1A17);
const Color _kMuted = Color(0xFF6A6152);
const Color _kOrange = Color(0xFFFF4B2B);
const Color _kYellow = Color(0xFFFFC631);
const Color _kTagBeige = Color(0xFFFFEFD2);
const Color _kGreen = Color(0xFF1E9E5A);
const Color _kGreenBg = Color(0xFFDFF3E6);
const Color _kExpiredBg = Color(0xFFFFE3E3);
const Color _kExpiredFg = Color(0xFFD92D20);

/// Offer detail — "7 _ Offer _ claim": hero photo area with the deal
/// tile overlapping, status pills, title, shop card, description,
/// starts/ends boxes, the how-to-redeem card for the offer's redeem
/// kind, and a bottom bar with distance (→ directions) + the
/// kind's primary CTA (claim / show / code).
///
/// Everything shown comes from the [HomeOffer] feed record; fields the
/// feed doesn't provide (claims left, shop area, description on
/// sample data) are simply omitted rather than invented.
class OfferDetailScreen extends StatefulWidget {
  const OfferDetailScreen({
    super.key,
    required this.offer,
    required this.fix,
    this.signedInPhone,
    this.saved = false,
    this.onToggleSave,
    this.dataService,
    this.phoneAuthService,
    this.onOpenShop,
  });

  final HomeOffer offer;

  /// User fix — shop position is fix + offer offset (directions).
  final LatLng fix;
  final String? signedInPhone;
  final bool saved;
  final VoidCallback? onToggleSave;
  final NearZoopDataService? dataService;
  final PhoneAuthService? phoneAuthService;

  /// Tapping the shop card opens the Business details screen.
  final VoidCallback? onOpenShop;

  @override
  State<OfferDetailScreen> createState() => _OfferDetailScreenState();
}

class _OfferDetailScreenState extends State<OfferDetailScreen> {
  late bool _saved = widget.saved;
  bool _busy = false;

  HomeOffer get _offer => widget.offer;
  bool get _signedIn => (widget.signedInPhone ?? '').isNotEmpty;
  String get _kind => _offer.redeemKind ?? 'coupon';

  String get _distanceLabel => _offer.distanceKm < 1
      ? '${(_offer.distanceKm * 1000).round()} m'
      : '${_offer.distanceKm.toStringAsFixed(1)} km';

  LatLng get _shopLatLng {
    final double lat = widget.fix.latitude + _offer.offsetKm.dy / 111.32;
    final double lng =
        widget.fix.longitude +
        _offer.offsetKm.dx /
            (111.32 *
                math.max(math.cos(widget.fix.latitude * math.pi / 180), 0.01));
    return LatLng(lat, lng);
  }

  String get _rawOfferId {
    final String prefix = '${_offer.shopUid}_';
    return _offer.id.startsWith(prefix)
        ? _offer.id.substring(prefix.length)
        : _offer.id;
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message), backgroundColor: _kInk));
  }

  Future<void> _openDirections() async {
    final LatLng dest = _shopLatLng;
    final Uri url = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${dest.latitude},${dest.longitude}',
    );
    final bool ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok && mounted) _snack('Directions are unavailable right now.');
  }

  void _toggleSave() {
    setState(() => _saved = !_saved);
    widget.onToggleSave?.call();
  }

  Future<void> _share() async {
    // No share plugin yet: copy the offer line instead of faking a sheet.
    final String text = '${_offer.title} at ${_offer.shopName} — via NearZoop';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _snack('Offer details copied.');
  }

  Future<void> _claim() async {
    if (_busy) return;
    if (!_signedIn) {
      final bool? ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => SignInScreen(
            phoneAuthService: widget.phoneAuthService,
            title: 'Sign in to claim this coupon',
            subtitle: 'Sign in to claim this coupon so the shop can verify it’s yours.',
          ),
        ),
      );
      if (!mounted || ok != true) return;
    }
    if (_offer.shopUid.isEmpty) {
      _snack('Claiming isn’t available for this offer yet.');
      return;
    }
    setState(() => _busy = true);
    try {
      final NearZoopDataService service =
          widget.dataService ?? NearZoopDataService();
      final String code = await service.claimCoupon(
        shopUid: _offer.shopUid,
        shopName: _offer.shopName,
        offerId: _rawOfferId,
        offerTitle: _offer.title,
        discountLabel: '${_offer.tileLabel} ${_offer.tileSub}'.trim(),
        endsAtIso: _offer.endsAtIso,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          backgroundColor: _kCream,
          title: const Text('Coupon claimed'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Show this code at ${_offer.shopName}:',
                style: const TextStyle(color: _kMuted),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  code,
                  style: const TextStyle(
                    fontFamily: 'IBMPlexMono',
                    fontWeight: FontWeight.w700,
                    fontSize: 26,
                    letterSpacing: 2,
                    color: _kInk,
                  ),
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } on StateError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Could not claim this coupon. Try again.');
    }
  }

  void _primaryAction() {
    switch (_kind) {
      case 'screen':
        _snack('Show this screen at the counter before paying.');
      case 'code':
        _snack(
          _offer.redeemCode != null
              ? 'Mention code ${_offer.redeemCode} at the counter.'
              : 'Mention the code from this offer at the counter.',
        );
      case 'custom':
        _snack(_offer.redeemCustom ?? 'Follow the instructions above.');
      default: // coupon
        _claim();
    }
  }

  String get _ctaLabel => switch (_kind) {
    'screen' => 'Show at counter',
    'code' => 'Use code',
    'custom' => 'How to redeem',
    _ => 'Claim offer',
  };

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
              padding: EdgeInsets.zero,
              children: <Widget>[
                _hero(u, insets),
                Padding(
                  padding: EdgeInsets.fromLTRB(18 * u, 52 * u, 18 * u, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Wrap(
                        spacing: 8 * u,
                        runSpacing: 8 * u,
                        children: <Widget>[_statusPill(u)],
                      ),
                      SizedBox(height: 14 * u),
                      Text(
                        _offer.title,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w900,
                          fontSize: 30 * u,
                          height: 1.12,
                          letterSpacing: -0.5 * u,
                          color: _kInk,
                        ),
                      ),
                      SizedBox(height: 16 * u),
                      _shopCard(u),
                      if ((_offer.description ?? '').isNotEmpty) ...<Widget>[
                        SizedBox(height: 18 * u),
                        Text(
                          _offer.description!,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w400,
                            fontSize: 15 * u,
                            height: 1.45,
                            color: _kInk,
                          ),
                        ),
                      ],
                      SizedBox(height: 18 * u),
                      _datesRow(u),
                      SizedBox(height: 18 * u),
                      _redeemCard(u),
                      SizedBox(height: 24 * u),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _bottomBar(u, insets),
        ],
      ),
    );
  }

  Widget _hero(double u, EdgeInsets insets) {
    final String? photo = _offer.shopPhotoUrl;
    return SizedBox(
      height: 200 * u,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            child: photo != null && photo.isNotEmpty
                ? Image.network(
                    photo,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const _StripesPainterWidget(),
                  )
                : const _StripesPainterWidget(),
          ),
          if (photo == null || photo.isEmpty)
            Positioned.fill(
              child: Center(
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 14 * u,
                    vertical: 6 * u,
                  ),
                  decoration: BoxDecoration(
                    color: _kWhite.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(999 * u),
                  ),
                  child: Text(
                    'offer photo · ${_offer.shopName}',
                    style: TextStyle(
                      fontFamily: 'IBMPlexMono',
                      fontSize: 12 * u,
                      letterSpacing: 0.6 * u,
                      color: _kMuted,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 14 * u,
            top: insets.top + 10 * u,
            child: _circleButton(
              u,
              icon: Icons.arrow_back_ios_new,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Positioned(
            right: 14 * u,
            top: insets.top + 10 * u,
            child: Row(
              children: <Widget>[
                _circleButton(u, icon: Icons.upload_outlined, onTap: _share),
                SizedBox(width: 10 * u),
                _circleButton(
                  u,
                  icon: _saved ? Icons.bookmark : Icons.bookmark_border,
                  iconColor: _saved ? _kOrange : _kInk,
                  onTap: _toggleSave,
                ),
              ],
            ),
          ),
          Positioned(
            left: 18 * u,
            bottom: -38 * u,
            child: Transform.rotate(
              angle: -0.05,
              child: Container(
                width: 118 * u,
                height: 118 * u,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _offer.expired
                      ? const Color(0xFFD9D9D2)
                      : _offer.tileColor,
                  borderRadius: BorderRadius.circular(20 * u),
                  border: Border.all(color: _kInk, width: 2 * u),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: _kInk,
                      offset: Offset(3 * u, 3 * u),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      _offer.tileLabel,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 34 * u,
                        color: _offer.expired
                            ? const Color(0xFF8A8578)
                            : _offer.tileForeground,
                      ),
                    ),
                    Text(
                      _offer.tileSub,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                        fontSize: 13 * u,
                        letterSpacing: 1.2 * u,
                        color: _offer.expired
                            ? const Color(0xFF8A8578)
                            : _offer.tileForeground,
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

  Widget _circleButton(
    double u, {
    required IconData icon,
    Color? iconColor,
    required VoidCallback onTap,
  }) {
    return TapFeedback.pill(
      onTap: onTap,
      child: Container(
        width: 48 * u,
        height: 48 * u,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _kWhite,
          shape: BoxShape.circle,
          border: Border.all(color: _kInk, width: 1.8 * u),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: _kInk,
              offset: Offset(2.5 * u, 2.5 * u),
              blurRadius: 0,
            ),
          ],
        ),
        child: Icon(icon, size: 20 * u, color: iconColor ?? _kInk),
      ),
    );
  }

  Widget _statusPill(double u) {
    if (_offer.expired) {
      return _pill(u, bg: _kExpiredBg, fg: _kExpiredFg, label: 'Expired');
    }
    return _pill(u, bg: _kGreenBg, fg: _kGreen, label: '● Active');
  }

  Widget _pill(
    double u, {
    required Color bg,
    required Color fg,
    required String label,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12 * u, vertical: 7 * u),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999 * u),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w700,
          fontSize: 13 * u,
          color: fg,
        ),
      ),
    );
  }

  Widget _shopCard(double u) {
    final String initial = _offer.shopName.isNotEmpty
        ? _offer.shopName[0].toUpperCase()
        : 'N';
    return GestureDetector(
      onTap: widget.onOpenShop,
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(16 * u),
          border: Border.all(color: _kInk, width: 1.8 * u),
        ),
        padding: EdgeInsets.all(14 * u),
        child: Row(
          children: <Widget>[
            Container(
              width: 48 * u,
              height: 48 * u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _kYellow,
                borderRadius: BorderRadius.circular(12 * u),
              ),
              child: Text(
                initial,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w900,
                  fontSize: 22 * u,
                  color: _kInk,
                ),
              ),
            ),
            SizedBox(width: 12 * u),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _offer.shopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 16 * u,
                      color: _kInk,
                    ),
                  ),
                  SizedBox(height: 2 * u),
                  Text(
                    '$_distanceLabel away',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 13.5 * u,
                      color: _kMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20 * u, color: _kMuted),
          ],
        ),
      ),
    );
  }

  Widget _datesRow(double u) {
    final String endsValue =
        _offer.endsFullLabel ?? _offer.endsLabel.replaceFirst('Ends ', '');
    final List<Widget> boxes = <Widget>[];
    if (_offer.startsLabel != null) {
      boxes.add(Expanded(child: _dateBox(u, 'STARTS', _offer.startsLabel!)));
      boxes.add(SizedBox(width: 10 * u));
    }
    boxes.add(Expanded(child: _dateBox(u, 'ENDS', endsValue)));
    return Row(children: boxes);
  }

  Widget _dateBox(double u, String label, String value) {
    return Container(
      padding: EdgeInsets.all(14 * u),
      decoration: BoxDecoration(
        color: _kTagBeige,
        borderRadius: BorderRadius.circular(14 * u),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontFamily: 'IBMPlexMono',
              fontWeight: FontWeight.w500,
              fontSize: 11 * u,
              letterSpacing: 1.4 * u,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 4 * u),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w800,
              fontSize: 15 * u,
              color: _kInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget _redeemCard(double u) {
    final ({String title, List<String> steps}) content = switch (_kind) {
      'screen' => (
        title: 'Show at the counter',
        steps: <String>[
          'Open this offer at the counter.',
          'Show the screen to the shop before paying.',
        ],
      ),
      'code' => (
        title: 'Use the code',
        steps: <String>[
          if (_offer.redeemCode != null) 'Code: ${_offer.redeemCode}',
          'Mention this code to the shop when you pay.',
        ],
      ),
      'custom' => (
        title: 'How to redeem',
        steps: <String>[
          _offer.redeemCustom ?? 'Follow the instructions from the shop.',
        ],
      ),
      _ => (
        title: 'Claim a coupon',
        steps: <String>[
          _signedIn
              ? 'Claim the coupon below.'
              : 'Claim the coupon in the app (sign-in needed).',
          'Show the QR at the counter within 24 h.',
        ],
      ),
    };
    return Container(
      decoration: BoxDecoration(
        color: _kYellow,
        borderRadius: BorderRadius.circular(18 * u),
        border: Border.all(color: _kInk, width: 2 * u),
        boxShadow: <BoxShadow>[
          BoxShadow(color: _kInk, offset: Offset(3 * u, 3 * u), blurRadius: 0),
        ],
      ),
      padding: EdgeInsets.all(16 * u),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.confirmation_number_outlined,
                size: 16 * u,
                color: _kInk,
              ),
              SizedBox(width: 8 * u),
              Text(
                'HOW TO REDEEM',
                style: TextStyle(
                  fontFamily: 'IBMPlexMono',
                  fontWeight: FontWeight.w500,
                  fontSize: 12 * u,
                  letterSpacing: 1.6 * u,
                  color: _kInk,
                ),
              ),
            ],
          ),
          SizedBox(height: 10 * u),
          Text(
            content.title,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 22 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 8 * u),
          for (int i = 0; i < content.steps.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i < content.steps.length - 1 ? 4 * u : 0,
              ),
              child: Text(
                '${i + 1}. ${content.steps[i]}',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                  fontSize: 14.5 * u,
                  height: 1.35,
                  color: _kInk,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bottomBar(double u, EdgeInsets insets) {
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        border: Border(
          top: BorderSide(color: _kInk, width: 2 * u),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        14 * u,
        12 * u,
        14 * u,
        insets.bottom + 12 * u,
      ),
      child: Row(
        children: <Widget>[
          TapFeedback.sticker(
            onTap: _openDirections,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 14 * u,
                vertical: 12 * u,
              ),
              decoration: BoxDecoration(
                color: _kWhite,
                borderRadius: BorderRadius.circular(14 * u),
                border: Border.all(color: _kInk, width: 1.8 * u),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: _kInk,
                    offset: Offset(2.5 * u, 2.5 * u),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.navigation_outlined, size: 18 * u, color: _kInk),
                  SizedBox(width: 8 * u),
                  Text(
                    _distanceLabel,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 15 * u,
                      color: _kInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(width: 10 * u),
          Expanded(
            child: SignInCta(
              label: _ctaLabel,
              onTap: _offer.expired ? null : _primaryAction,
              busy: _busy,
              width: double.infinity,
              height: 52 * u,
              fontSize: 16 * u,
            ),
          ),
        ],
      ),
    );
  }
}

/// Diagonal cream stripes behind the deal tile (the design's
/// offer-photo placeholder ground).
class _StripesPainterWidget extends StatelessWidget {
  const _StripesPainterWidget();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _StripesPainter());
  }
}

class _StripesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFBF3DE),
    );
    final Paint stripe = Paint()
      ..color = const Color(0xFFF3E7C8)
      ..strokeWidth = size.width * 0.035
      ..style = PaintingStyle.stroke;
    final double step = size.width * 0.07;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height * 0.6, 0),
        stripe,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
