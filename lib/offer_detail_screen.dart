import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:share_plus/share_plus.dart';

import 'coupon_pass_screen.dart';
import 'data_service.dart';
import 'home_screen.dart';
import 'phone_auth_service.dart';
import 'report_problem_screen.dart';
import 'sign_in_screen.dart';
import 'src/analytics.dart';
import 'review_sheet.dart';
import 'src/recent_views_store.dart';
import 'widgets/cached_app_image.dart';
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
    this.allOffers = const <HomeOffer>[],
    this.onSeeActiveOffers,
    this.onOpenOffer,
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

  /// Catalogue for "Still on nearby" (ended state) — the shop's
  /// other live offers closest first.
  final List<HomeOffer> allOffers;

  /// "See active offers nearby" (ended state). When null the
  /// button simply pops back to Home.
  final VoidCallback? onSeeActiveOffers;

  /// Still-on-nearby card tap (Home supplies its opener).
  final ValueChanged<HomeOffer>? onOpenOffer;

  @override
  State<OfferDetailScreen> createState() => _OfferDetailScreenState();
}

class _OfferDetailScreenState extends State<OfferDetailScreen> {
  late bool _saved = widget.saved;

  @override
  void initState() {
    super.initState();
    // Record for Recently viewed (deduped, moved to front).
    unawaited(recordOfferView(widget.offer.id));
    // Product analytics mirror of the web's CustomerOffer open:
    // GA event + the merchant's view counters (fire-and-forget).
    trackScreen('offer_detail');
    track('offer_viewed', <String, Object?>{
      'offer_id': _rawOfferId,
      'shop_uid': _offer.shopUid,
      'category': _offer.category,
      'redeem_kind': _kind,
      'distance_bucket': Analytics.distanceBucket(_offer.distanceKm),
      'expired': _offer.expired ? 1 : 0,
    });
    NearZoopDataService? service = widget.dataService;
    if (service == null) {
      try {
        service = NearZoopDataService();
      } catch (_) {
        service = null;
      }
    }
    service?.countOfferView(_offer.shopUid, _rawOfferId);
    if (service != null && _signedInNow && _offer.shopUid.isNotEmpty) {
      unawaited(
        service
            .findMyCoupon(_rawOfferId)
            .then((CouponRecord? c) {
              if (!mounted) return;
              if (c != null) setState(() => _alreadyClaimed = true);
            })
            .catchError((Object _) {}),
      );
      _reviewSub?.cancel();
      _reviewSub = service.watchShopReviews(_offer.shopUid).listen((
        ({List<ReviewRecord> reviews, int count, double average}) summary,
      ) {
        if (!mounted) return;
        setState(() => _reviewSummary = summary);
      }, onError: (Object _) {});
    }
  }

  @override
  void dispose() {
    _reviewSub?.cancel();
    super.dispose();
  }

  bool _busy = false;
  bool _alreadyClaimed = false;
  StreamSubscription<({List<ReviewRecord> reviews, int count, double average})>?
  _reviewSub;
  ({List<ReviewRecord> reviews, int count, double average})? _reviewSummary;
  late bool _signedInNow = (widget.signedInPhone ?? '').isNotEmpty;

  HomeOffer get _offer => widget.offer;
  bool get _signedIn => _signedInNow;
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
    track(_saved ? 'offer_saved' : 'offer_unsaved', <String, Object?>{
      'offer_id': _rawOfferId,
      'shop_uid': _offer.shopUid,
    });
    widget.onToggleSave?.call();
  }

  Future<void> _share() async {
    final String code = _offer.redeemCode ?? _rawOfferId.toLowerCase();
    final String slug = code.replaceAll(RegExp(r'[^a-z0-9]+'), '');
    final String text =
        '${_offer.title} at ${_offer.shopName} — via NearZoop\n'
        '${_offer.endsFullLabel != null ? 'Ends ${_offer.endsFullLabel} · ' : ''}nearzoop.in/o/$slug';
    track('offer_shared', <String, Object?>{
      'offer_id': _rawOfferId,
      'shop_uid': _offer.shopUid,
    });
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      _snack('Offer details copied.');
    }
  }

  Future<void> _openReport() async {
    if (!_signedInNow) {
      final bool? ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => SignInScreen(
            phoneAuthService: widget.phoneAuthService,
            title: 'Sign in to report',
            subtitle: 'Sign in to report a problem with this offer.',
          ),
        ),
      );
      if (!mounted || ok != true) return;
      setState(() => _signedInNow = true);
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReportProblemScreen(offer: _offer, dataService: widget.dataService),
      ),
    );
  }

  /// Signs in if needed, checks for an existing coupon, shows the
  /// confirm sheet, then claims. Already-claimed users get the
  /// "already claimed" sheet instead of a second coupon.
  Future<void> _claim() async {
    if (_busy || _alreadyClaimed) return;
    if (!_signedInNow) {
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
      setState(() => _signedInNow = true);
    }
    if (_offer.shopUid.isEmpty) {
      _snack('Claiming isn’t available for this offer yet.');
      return;
    }
    setState(() => _busy = true);
    try {
      final NearZoopDataService service =
          widget.dataService ?? NearZoopDataService();
      final CouponRecord? existing = await service.findMyCoupon(_rawOfferId);
      if (!mounted) return;
      setState(() => _busy = false);
      if (existing != null) {
        setState(() => _alreadyClaimed = true);
        await _showAlreadyClaimed(existing);
        return;
      }
      final bool? confirmed = await _showClaimConfirmSheet();
      if (!mounted || confirmed != true) return;
      setState(() => _busy = true);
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
      track('coupon_claimed', <String, Object?>{
        'offer_id': _rawOfferId,
        'shop_uid': _offer.shopUid,
        'category': _offer.category,
      });
      setState(() => _alreadyClaimed = true);
      // The pass shows the server doc (streamed live); this record is
      // the just-created snapshot so the pass renders instantly.
      await _openCouponPass(
        CouponRecord(
          code: code,
          shopUid: _offer.shopUid,
          shopName: _offer.shopName,
          offerId: _rawOfferId,
          offerTitle: _offer.title,
          discountLabel: '${_offer.tileLabel} ${_offer.tileSub}'.trim(),
          customerUid: '',
          claimedAt: DateTime.now().toUtc().toIso8601String(),
          endsAt: _offer.endsAtIso,
        ),
      );
      // Ask for a review about the experience right after claiming
      // (dismissible — never blocks the coupon pass).
      if (mounted && _offer.shopUid.isNotEmpty) {
        await _openReviewSheet(askOfferRating: true);
      }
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

  Future<bool?> _showClaimConfirmSheet() {
    final double u = MediaQuery.sizeOf(context).width / 396;
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: _kCream,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24 * u)),
      ),
      builder: (BuildContext sheetContext) => ClaimConfirmSheet(
        offer: _offer,
        distanceLabel: _distanceLabel,
        onCancel: () => Navigator.of(sheetContext).pop(false),
        onConfirm: () => Navigator.of(sheetContext).pop(true),
      ),
    );
  }

  Future<void> _showAlreadyClaimed(CouponRecord existing) async {
    final double u = MediaQuery.sizeOf(context).width / 396;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _kCream,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24 * u)),
      ),
      builder: (BuildContext sheetContext) => AlreadyClaimedSheet(
        shopName: _offer.shopName,
        onOpenCoupon: () async {
          Navigator.of(sheetContext).pop();
          await _openCouponPass(existing);
        },
      ),
    );
  }

  Future<void> _openReviewSheet({required bool askOfferRating}) async {
    final double u = MediaQuery.sizeOf(context).width / 396;
    await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: _kCream,
      showDragHandle: true,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24 * u)),
      ),
      builder: (BuildContext sheetContext) => ReviewSheet(
        shopUid: _offer.shopUid,
        shopName: _offer.shopName,
        offerId: _rawOfferId,
        offerTitle: _offer.title,
        askOfferRating: askOfferRating,
        dataService: widget.dataService,
        signedInPhone: widget.signedInPhone,
        phoneAuthService: widget.phoneAuthService,
      ),
    );
  }

  /// Opens the coupon pass for a server coupon record. The pass
  /// streams `coupons/{code}` itself, so this record is only the
  /// instant first paint — the server doc decides the state.
  Future<void> _openCouponPass(CouponRecord coupon) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CouponPassScreen(
          code: coupon.code,
          initialCoupon: coupon,
          headerColor: _offer.tileColor,
          headerForeground: _offer.tileForeground,
          terms: _offer.description,
          dataService: widget.dataService,
        ),
      ),
    );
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

  /// The shop's other live offers, closest first (for the ended
  /// state's "Still on nearby").
  List<HomeOffer> get _stillLiveOffers {
    if (widget.allOffers.isEmpty) return <HomeOffer>[];
    final List<HomeOffer> list =
        widget.allOffers
            .where(
              (HomeOffer o) =>
                  o.shopName == _offer.shopName &&
                  o.id != _offer.id &&
                  !o.expired,
            )
            .toList()
          ..sort(
            (HomeOffer a, HomeOffer b) => a.distanceKm.compareTo(b.distanceKm),
          );
    return list.take(3).toList();
  }

  Widget _endedBanner(double u) {
    final String ends = _offer.endsFullLabel ?? 'recently';
    return Container(
      padding: EdgeInsets.all(14 * u),
      decoration: BoxDecoration(
        color: _kExpiredBg,
        borderRadius: BorderRadius.circular(16 * u),
        border: Border.all(color: _kInk, width: 1.6 * u),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.schedule, size: 20 * u, color: _kInk),
          SizedBox(width: 12 * u),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15 * u,
                  height: 1.35,
                  color: _kInk,
                ),
                children: <InlineSpan>[
                  TextSpan(
                    text: 'This offer ended on $ends. ',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const TextSpan(text: 'It can’t be redeemed any more.'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String get _ctaLabel {
    if (_alreadyClaimed && _kind == 'coupon') return 'Claimed';
    return switch (_kind) {
      'screen' => 'Show at counter',
      'code' => 'Use code',
      'custom' => 'How to redeem',
      _ => 'Claim offer',
    };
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
                      if (_offer.expired) ...<Widget>[
                        SizedBox(height: 16 * u),
                        _endedBanner(u),
                      ],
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
                      if (!_offer.expired) ...<Widget>[
                        SizedBox(height: 18 * u),
                        _redeemCard(u),
                      ],
                      if (_offer.shopUid.isNotEmpty) ...<Widget>[
                        SizedBox(height: 22 * u),
                        _reviewsSection(u),
                      ],
                      if (_offer.expired &&
                          _stillLiveOffers.isNotEmpty) ...<Widget>[
                        SizedBox(height: 24 * u),
                        Text(
                          'Still on nearby',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w900,
                            fontSize: 22 * u,
                            letterSpacing: -0.3 * u,
                            color: _kInk,
                          ),
                        ),
                        SizedBox(height: 12 * u),
                        for (
                          int i = 0;
                          i < _stillLiveOffers.length;
                          i++
                        ) ...<Widget>[
                          if (i > 0) SizedBox(height: 12 * u),
                          HomeOfferCard(
                            u: u,
                            offer: _stillLiveOffers[i],
                            saved: false,
                            selected: false,
                            onTap: () =>
                                widget.onOpenOffer?.call(_stillLiveOffers[i]),
                            onToggleSave: () {},
                          ),
                        ],
                      ],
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
                ? CachedAppImage(
                    url: photo,
                    fit: BoxFit.cover,
                    errorWidget: const _StripesPainterWidget(),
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
                _circleButton(u, icon: Icons.flag_outlined, onTap: _openReport),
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
      final DateTime? startsAt = _offer.startsAtIso == null
          ? null
          : DateTime.tryParse(_offer.startsAtIso!);
      final String label = startsAt != null && !startsAt.isAfter(DateTime.now())
          ? 'STARTED ON'
          : 'STARTS';
      boxes.add(Expanded(child: _dateBox(u, label, _offer.startsLabel!)));
      boxes.add(SizedBox(width: 10 * u));
    }
    boxes.add(Expanded(child: _dateBox(u, 'ENDS', endsValue)));
    return Row(children: boxes);
  }

  /// Play-Store-style reviews section (average + star breakdown +
  /// recent reviews + "Write a review"). Reads the same public
  /// `shops/{uid}/reviews` collection as the web app.
  Widget _reviewsSection(double u) {
    final ({List<ReviewRecord> reviews, int count, double average})? summary =
        _reviewSummary;
    final int count = summary?.count ?? 0;
    final double average = summary?.average ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Reviews',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: 22 * u,
            letterSpacing: -0.3 * u,
            color: _kInk,
          ),
        ),
        SizedBox(height: 12 * u),
        Container(
          padding: EdgeInsets.all(16 * u),
          decoration: BoxDecoration(
            color: _kWhite,
            borderRadius: BorderRadius.circular(18 * u),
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        count == 0 ? '—' : average.toStringAsFixed(1),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w900,
                          fontSize: 34 * u,
                          color: _kInk,
                        ),
                      ),
                      Text(
                        count == 1 ? '1 review' : '$count reviews',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w500,
                          fontSize: 13 * u,
                          color: _kMuted,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(width: 18 * u),
                  Expanded(
                    child: Column(
                      children: <Widget>[
                        for (int star = 5; star >= 1; star--)
                          _ratingBar(u, star, summary?.reviews ?? const []),
                      ],
                    ),
                  ),
                ],
              ),
              if (count > 0) ...<Widget>[
                Divider(height: 20 * u, color: _kDivider()),
                for (final ReviewRecord r
                    in (summary?.reviews ?? const []).take(5))
                  Padding(
                    padding: EdgeInsets.only(bottom: 14 * u),
                    child: _reviewTile(u, r),
                  ),
              ] else
                Padding(
                  padding: EdgeInsets.only(top: 4 * u),
                  child: Text(
                    'No reviews yet. Be the first to rate ${_offer.shopName}.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 13.5 * u,
                      color: _kMuted,
                    ),
                  ),
                ),
              Divider(height: 20 * u, color: _kDivider()),
              SignInCta(
                label: 'Write a review',
                icon: Icons.rate_review_outlined,
                filled: false,
                width: double.infinity,
                height: 48 * u,
                fontSize: 15 * u,
                onTap: () => _openReviewSheet(askOfferRating: false),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _ratingBar(double u, int star, List<ReviewRecord> reviews) {
    final int total = reviews.length;
    final int matches = reviews
        .where((ReviewRecord r) => r.rating == star)
        .length;
    final double pct = total == 0 ? 0 : matches / total;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 1.5 * u),
      child: Row(
        children: <Widget>[
          Text(
            '$star',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: 11 * u,
              color: _kMuted,
            ),
          ),
          Icon(Icons.star, size: 11 * u, color: const Color(0xFFF5B921)),
          SizedBox(width: 6 * u),
          Expanded(
            child: Container(
              height: 6 * u,
              decoration: BoxDecoration(
                color: const Color(0xFFEDE4CE),
                borderRadius: BorderRadius.circular(999 * u),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: pct,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E9E5A),
                    borderRadius: BorderRadius.circular(999 * u),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewTile(double u, ReviewRecord r) {
    final String initial = (r.customerName ?? 'C').isNotEmpty
        ? (r.customerName ?? 'C')[0].toUpperCase()
        : 'C';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 34 * u,
          height: 34 * u,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: _kTagBeige, shape: BoxShape.circle),
          child: Text(
            initial,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w800,
              fontSize: 14 * u,
              color: _kInk,
            ),
          ),
        ),
        SizedBox(width: 10 * u),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      (r.customerName ?? 'Customer').isEmpty
                          ? 'Customer'
                          : r.customerName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 14 * u,
                        color: _kInk,
                      ),
                    ),
                  ),
                  for (int i = 0; i < 5; i++)
                    Icon(
                      Icons.star,
                      size: 13 * u,
                      color: i < r.rating
                          ? const Color(0xFFF5B921)
                          : const Color(0xFFE3D9C2),
                    ),
                ],
              ),
              if ((r.comment ?? '').isNotEmpty) ...<Widget>[
                SizedBox(height: 3 * u),
                Text(
                  r.comment!,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w400,
                    fontSize: 13.5 * u,
                    height: 1.35,
                    color: _kMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Disabled "Claimed" button — visually quiet, no ripple, no action.
  Widget _claimedButton(double u) {
    return Container(
      width: double.infinity,
      height: 52 * u,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFE6E1D3),
        borderRadius: BorderRadius.circular(52 * u * 0.2),
        border: Border.all(
          color: _kMuted.withValues(alpha: 0.5),
          width: 1.8 * u,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.check, size: 18 * u, color: _kMuted),
          SizedBox(width: 7 * u),
          Text(
            'Claimed',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w800,
              fontSize: 16 * u,
              color: _kMuted,
            ),
          ),
        ],
      ),
    );
  }

  Color _kDivider() => const Color(0xFFE7DCC2);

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
            child: _offer.expired
                ? SignInCta(
                    label: 'See active offers nearby',
                    filled: false,
                    width: double.infinity,
                    height: 52 * u,
                    fontSize: 15 * u,
                    onTap: () {
                      if (widget.onSeeActiveOffers != null) {
                        widget.onSeeActiveOffers!();
                      } else {
                        Navigator.of(context).pop();
                      }
                    },
                  )
                : _alreadyClaimed && _kind == 'coupon'
                ? _claimedButton(u)
                : SignInCta(
                    label: _ctaLabel,
                    onTap: _primaryAction,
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

/// Deal tile used in the claim sheets (same artwork as cards/hero).
Widget _sheetDealTile(double u, HomeOffer offer, double size) {
  final Color fg = offer.expired
      ? const Color(0xFF8A8578)
      : offer.tileForeground;
  return Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: offer.expired ? const Color(0xFFD9D9D2) : offer.tileColor,
      borderRadius: BorderRadius.circular(size * 0.17),
      border: Border.all(color: _kInk, width: 1.8 * u),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Text(
          offer.tileLabel,
          maxLines: 1,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w900,
            fontSize: size * 0.3,
            color: fg,
          ),
        ),
        Text(
          offer.tileSub,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: size * 0.13,
            letterSpacing: 1.2 * u,
            color: fg,
          ),
        ),
      ],
    ),
  );
}

/// Pre-claim confirmation sheet: offer summary, eligibility/availability/
/// expiry checks, the single-use-QR explainer, Cancel + Claim coupon.
class ClaimConfirmSheet extends StatelessWidget {
  const ClaimConfirmSheet({
    super.key,
    required this.offer,
    required this.distanceLabel,
    required this.onCancel,
    required this.onConfirm,
  });

  final HomeOffer offer;
  final String distanceLabel;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  Widget _checkRow(double u, {required bool ok, required String text}) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12 * u),
      child: Row(
        children: <Widget>[
          Container(
            width: 32 * u,
            height: 32 * u,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ok ? _kGreenBg : _kTagBeige,
              shape: BoxShape.circle,
            ),
            child: Icon(
              ok ? Icons.check : Icons.schedule,
              size: 17 * u,
              color: ok ? _kGreen : const Color(0xFFDD6B00),
            ),
          ),
          SizedBox(width: 12 * u),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 15 * u,
                color: _kInk,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    final String? endsShort = offer.endsFullLabel?.split(',').first;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20 * u,
        6 * u,
        20 * u,
        MediaQuery.paddingOf(context).bottom + 18 * u,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _sheetDealTile(u, offer, 84 * u),
              SizedBox(width: 14 * u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      offer.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w900,
                        fontSize: 21 * u,
                        height: 1.15,
                        color: _kInk,
                      ),
                    ),
                    SizedBox(height: 4 * u),
                    Text(
                      '${offer.shopName} · $distanceLabel',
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
            ],
          ),
          SizedBox(height: 20 * u),
          _checkRow(u, ok: true, text: 'Eligible — 1 claim per person'),
          _checkRow(u, ok: true, text: 'Available — claim before it ends'),
          _checkRow(
            u,
            ok: false,
            text: endsShort != null
                ? 'Use within 24 h of claiming, before $endsShort'
                : 'Use within 24 h of claiming',
          ),
          Text(
            'Claiming creates a single-use QR. Staff at ${offer.shopName} '
            'scan it at billing. Claiming isn’t a purchase.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              fontSize: 14 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 18 * u),
          Row(
            children: <Widget>[
              SignInCta(
                label: 'Cancel',
                onTap: onCancel,
                filled: false,
                width: 104 * u,
                height: 52 * u,
                fontSize: 15 * u,
              ),
              SizedBox(width: 10 * u),
              Expanded(
                child: SignInCta(
                  label: 'Claim coupon',
                  onTap: onConfirm,
                  icon: Icons.confirmation_number_outlined,
                  width: double.infinity,
                  height: 52 * u,
                  fontSize: 15 * u,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Already-claimed sheet: shown instead of the confirm sheet when the
/// user already has a coupon for this offer.
class AlreadyClaimedSheet extends StatelessWidget {
  const AlreadyClaimedSheet({
    super.key,
    required this.shopName,
    required this.onOpenCoupon,
  });

  final String shopName;
  final VoidCallback onOpenCoupon;

  @override
  Widget build(BuildContext context) {
    final double u = MediaQuery.sizeOf(context).width / 396;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20 * u,
        6 * u,
        20 * u,
        MediaQuery.paddingOf(context).bottom + 18 * u,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 14 * u,
                vertical: 7 * u,
              ),
              decoration: BoxDecoration(
                color: _kTagBeige,
                borderRadius: BorderRadius.circular(999 * u),
              ),
              child: Text(
                'Already claimed',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 13 * u,
                  color: const Color(0xFFDD6B00),
                ),
              ),
            ),
          ),
          SizedBox(height: 14 * u),
          Text(
            'You’ve already\nclaimed this one.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w900,
              fontSize: 30 * u,
              height: 1.12,
              letterSpacing: -0.5 * u,
              color: _kInk,
            ),
          ),
          SizedBox(height: 10 * u),
          Text(
            '$shopName allows one claim per person. Your coupon is in My coupons.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w400,
              fontSize: 15 * u,
              height: 1.4,
              color: _kMuted,
            ),
          ),
          SizedBox(height: 20 * u),
          SignInCta(
            label: 'Open my coupon',
            onTap: onOpenCoupon,
            icon: Icons.confirmation_number_outlined,
            width: double.infinity,
            height: 54 * u,
            fontSize: 16 * u,
          ),
        ],
      ),
    );
  }
}
